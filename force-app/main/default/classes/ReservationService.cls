/**
 * Service class for processing inbound PMS reservation events.
 * Orchestrates guest resolution, reservation upsert, line-item management,
 * voucher issuance, qualify-stay calculation, and voucher cancellation for
 * every Opera event received through ReservationListener.
 *
 * This service can be called by:
 * - ReservationListener (REST /v1/reservation/*)
 *
 * Key Features:
 * - Validates and normalises email and phone on the incoming payload (blacklist, format checks)
 * - Resolves or creates a guest Account via GuestManagementService with up to 3 retry attempts
 * - Upserts Reservation__c by combinedKey__c and Reservation_Line_Item__c by Combined_Key__c
 * - Throws CustomException on any non-recoverable reservation upsert error to prevent
 *   downstream voucher cancellation with a null reservation Id
 * - Issues Vouchers on qualified check-in events based on member tier and property facilities
 * - Cancels Issued vouchers when a reservation status is Cancelled
 * - Calculates cumulative stay nights and spend on check-out
 *
 * @group Services
 * @see ReservationListener
 * @see GuestManagementService
 * @see DatabaseUtils
 *
 * History:
 * 2026-07-03: DigitalAlchemy
 * Added file-level JSDoc, section dividers, and inline method comments.
 * Re-applied fix: throw CustomException on non-recoverable reservation upsert error in
 * doDMLReservation() to abort the transaction and prevent unintended voucher cancellation.
 *
 * 2026-07-15: DigitalAlchemy
 * Guest phone tracking enabled per Weber/Fiona decision (reverses the earlier
 * Fiona/Richard alignment that dropped it over booker-vs-guest ambiguity):
 * - createAndStampGuest stamps validated Phone_Number__c on PersonMobilePhone and
 *   creates a ContactPointPhone (upsertContactPointPhoneRecord, mirrors email pattern).
 * - Matched NON-member guests get the phone stamped only when PersonMobilePhone is
 *   blank (a booker phone must never overwrite a real guest phone) plus a CPP upsert.
 * - Member accounts are never touched from the reservation path.
 * Closes the mobile-enrollment account-reuse gap: enrollment matches on
 * Account.PersonMobilePhone, which reservation-created guests now carry.
 *
 * 2026-07-15: DigitalAlchemy
 * Qualify-logic alignment with NTT's merged version running in bg-full/PROD
 * (found during the bg-full deployment rehearsal): adopted compareCheckInOutDate
 * (arrival/departure vs target date) in isAfterProjectRelease /
 * isAfterMemberEnrollment / isAfterHotelEnrollment, replacing System.Today()
 * comparisons, and removed the check-in/check-out early return in
 * doCalculateQualifyStay. Prevents this deploy from reverting NTT's org-side
 * behaviour; also converges the bg-partial lineage with PROD.
 *
 * 2026-07-16: DigitalAlchemy
 * Instant-perk once-only guard (Weber, after the PROD double-issuance on WMP
 * go-live): doCreateVoucher skips when the org's reservation record already has
 * Instant_Perk_Vouchers_Issued__c = true (read via the combinedKey lookup in
 * doStampGuest) and stamps the flag when it issues; a cancellation resets the
 * flag after doCancelledVouchers revokes the set. Pairs with the same guard in
 * LoyaltyMembershipService.VoucherCreationByReservation (member-activation path).
 *
 * 2026-07-22: DigitalAlchemy
 * Defence-in-depth guard: doCancelledVouchers now returns early if reservation.Id is null instead
 * of calling the selector with it, and its status/reason literals now use VoucherConstants. Second,
 * independent layer on top of the 2026-07-03 doDMLReservation() guard — the selector itself
 * (VoucherSelector.selectVoucherByReservationIds) also strips null Ids now, so a null reservation
 * Id can no longer reach a voucher-cancellation query regardless of caller. Marked @TestVisible
 * (same pattern as VoucherExpirationBatch.markExpired) so tests can exercise both branches
 * directly instead of needing a full successful reservation-upsert DML setup.
 *
 * 2026-09-14 DigitalAlchemy
 * Add new field - Reservation.Total_Rate_Amount__c logic when doStampTotalUSD.
 *
 * 2026-11-02 James Jiang
 * doDMLReservationLineItem() redesign per SF assessment
 */
public class ReservationService {
    public virtual class ReservationCreation{
        private final String CHECK_IN_STATUS    = 'Checked In';
        private final String CHECK_OUT_STATUS   = 'Checked Out';
        private final String CANCEL_STATUS      = 'Cancelled';
        private final String GUEST_PMS_ID_KEY_SUFFIX = '_GST';
        private final Integer MAX_RETRY_ATTEMPTS = 3;
        private final Map<String,String> RESEVATION_STATUS_BY_OPERA_EVENT = new Map<String,String>{
            'NEW RESERVATION'       => 'Confirmed',
            'NEWRESERVATION'        => 'Confirmed',
            'ADD'                   => 'Confirmed',
            'UPDATE RESERVATION'    => 'Modified',
            'UPDATERESERVATION'     => 'Modified',
            'EDIT'                  => 'Modified',
            'CANCEL'                => this.CANCEL_STATUS,
            'CANCELED'              => this.CANCEL_STATUS,
            'CANCELLED'             => this.CANCEL_STATUS,
            'CHECK IN'              => this.CHECK_IN_STATUS,
            'CHECKIN'               => this.CHECK_IN_STATUS,
            'ADVANCE CHECK IN'      => this.CHECK_IN_STATUS,
            'CHECK OUT'             => this.CHECK_OUT_STATUS,
            'CHECKOUT'              => this.CHECK_OUT_STATUS
        };

        private ReservationRequest requestBody;
        private Map<String, ReservationMasterData__c> masterData;
        private Account guestRecord;
        @TestVisible
        private List<Voucher> vouchers;
        private List<Voucher> vouchersToBeCancelled;
        private List<Reservation__c> overlaspeReservations;
        private Set<Date> overlaspeDate;
        private Integer retryCount = 0;
        // True when the org's existing reservation record already has Instant_Perk_Vouchers_Issued__c = true
        // (read in doStampGuest from the combinedKey lookup) — doCreateVoucher skips issuance then (Weber 2026-07-16)
        private Boolean instantPerkAlreadyIssued = false;

        // ─── Public API ──────────────────────────────────────────────────────────

        // Initialises the creation context with the incoming request payload.
        public ReservationCreation(ReservationRequest payload){
            this.requestBody = payload;
            // System.debug('RESERVATION HOTEL : '+payload.reservation.get('Property__r.Hotel_Id__c'));
            this.vouchers = new List<Voucher>();
        }

        // Entry point: validates the payload, stamps enriched values, then persists all DML in order.
        public void execute(){
            this.doValidate();
            this.doStampValue();
            this.doDML();
        }

        // Returns the enriched request payload after execute() has run; assertions on in-memory state are safe here.
        public ReservationRequest getResult(){
            return this.requestBody;
        }

        // ─── Validation ──────────────────────────────────────────────────────────

        // Runs all payload validation steps (email and phone).
        private void doValidate(){
            this.doValidateEmailResult();
            this.doValidatePhoneResult();
        }

        // Clears or normalises Email__c based on format result, blacklisted domain, and blacklisted address.
        private void doValidateEmailResult(){
            if(this.requestBody.reservation.Email_Formatted_Result__c == null || this.requestBody.reservation.Email_Formatted_Result__c != 'Valid'){
                this.requestBody.reservation.Email__c = null;
            }
            if(this.requestBody.reservation.Email__c != this.requestBody.reservation.Email_Formatted__c && this.requestBody.reservation.Email_Formatted__c != null) this.requestBody.reservation.Email__c = this.requestBody.reservation.Email_Formatted__c;

            // 2.0) Blacklisted email domain -> move to Original_Email__c and clear Email__c, set Bad_Email_Reason__c = 'OTA'
            if(this.requestBody.reservation.Email__c != null){
                if (AccountUtils.proxyAgencyEmailDomainCheck(this.requestBody.reservation.Email__c)) {
                    this.requestBody.reservation.Original_Email__c = this.requestBody.reservation.Email__c;
                    this.requestBody.reservation.Bad_Email_Reason__c = 'OTA';
                    this.requestBody.reservation.Email__c = null;
                }else{
                    // 2.1) Blacklisted email -> move to Original_Email__c and clear Email__c, set Bad_Email_Reason__c = 'Email is Blacklisted'
                    if(AccountUtils.emailBlackListCheck(this.requestBody.reservation.Email__c)){
                        this.requestBody.reservation.Original_Email__c = this.requestBody.reservation.Email__c;
                        this.requestBody.reservation.Bad_Email_Reason__c = 'Email is Blacklisted';
                        this.requestBody.reservation.Email__c = null;
                    }
                }
            }
        }

        // Clears or normalises Phone_Number__c based on format result, invalid length, and blacklisted number.
        private void doValidatePhoneResult(){
            if(this.requestBody.reservation.Phone_Number_Formatted_Result__c == null || this.requestBody.reservation.Phone_Number_Formatted_Result__c != 'Valid'){
                this.requestBody.reservation.Phone_Number__c = null;
            }
            if(this.requestBody.reservation.Phone_Number__c != this.requestBody.reservation.Phone_Number_Formatted__c) this.requestBody.reservation.Phone_Number__c = this.requestBody.reservation.Phone_Number_Formatted__c;

            // 1.0) Validate phone number length -> move to Original_Phone__c and clear PersonMobilePhone if invalid, set Bad_Phone_Reason__c = 'Invalid Length'
            if(this.requestBody.reservation.Phone_Number__c != null){
                if(AccountUtils.phoneCharLengthCheck(this.requestBody.reservation.Phone_Number__c)){
                    this.requestBody.reservation.Original_Phone__c = this.requestBody.reservation.Phone_Number__c;
                    this.requestBody.reservation.Bad_Phone_Reason__c = 'Invalid Length';
                    this.requestBody.reservation.Phone_Number__c = null;
                }else{
                    // 1.1) Blacklisted phone number -> move to Original_Phone__c and clear PersonMobilePhone, set Bad_Phone_Reason__c = 'OTA'
                    if(AccountUtils.phoneBlackListCheck(this.requestBody.reservation.Phone_Number__c)){
                        this.requestBody.reservation.Original_Phone__c = this.requestBody.reservation.Phone_Number__c;
                        this.requestBody.reservation.Bad_Phone_Reason__c = 'OTA';
                        this.requestBody.reservation.Phone_Number__c = null;
                    }
                }
            }
        }

        // ─── Stamp / Enrich ──────────────────────────────────────────────────────

        // Orchestrates all enrichment steps in the correct dependency order before DML.
        private void doStampValue(){
            this.doStampProperty();
            this.doStampGuest();
            this.doGetOverlaspeReservation();
            this.doStampReservationStatus();
            this.doStampMasterData();
            this.doStampTransactionEmail();
            this.doCalculateQualifyStay();
            this.doStampTotalUSD();
            this.doStampOTAEmail();
            this.doStampAfterTax();
            this.doStampTotalNightStay();

            System.debug('Request : '+JSON.serialize(this.requestBody));
            if(this.requestBody.reservation.Reservation_Status__c== CHECK_OUT_STATUS) this.doCalculateTotalAmountAndTotalStay();
            if(this.requestBody.reservation.Guest__c!=null && this.requestBody.reservation.Reservation_Status__c== CHECK_IN_STATUS){
                System.debug('test passing this');
                this.doCreateVoucher();
            }
            //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber): a cancelled
            //reservation has its vouchers revoked (doCancelledVouchers), so reset the flag — a reinstated
            //booking may legitimately issue again
            if(this.requestBody.reservation.Reservation_Status__c == this.CANCEL_STATUS){
                this.requestBody.reservation.Instant_Perk_Vouchers_Issued__c = false;
            }
            this.requestBody.reservation.isChangeByAPI__c = true;
        }

        // Resolves the Property__c lookup from pmsHotelId and stamps Property__r for downstream key builders.
        private void doStampProperty(){
            if(this.requestBody.pmsHotelId!= null){
                this.requestBody.reservation.PMSHotelId__c = this.requestBody.pmsHotelId;
                Property__c pmsProperty = PropertySelector.selectPropertyByPMSHotelId(this.requestBody.pmsHotelId);
                if(pmsProperty.Id != null)this.requestBody.reservation.Property__r = pmsProperty;

                System.debug('PMS Hotel Id '+this.requestBody.pmsHotelId);
                System.debug('PMS Hotel property '+pmsProperty);
            }
        }

        // Resolves the guest Account (or creates one) and stamps Guest__c; sets Member_Reservation_Qualifications__c when matched to a member.
        private void doStampGuest(){
            List<GuestPMSId__c> pmsIds = new List<GuestPMSId__c>();

            Reservation__c currentReservation = ReservationSelector.selectReservationByCombinedKey(this.requestBody.reservation.combinedKey__c);
            //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber): remember whether
            //this reservation already had its instant-perk set issued (by any path) before this event
            this.instantPerkAlreadyIssued = currentReservation != null && currentReservation.Instant_Perk_Vouchers_Issued__c == true;

            GuestManagementService.ReservationGuestRequest req = new GuestManagementService.ReservationGuestRequest();
            req.existingGuestId  = currentReservation?.Guest__c;
            req.isManualAudit    = currentReservation?.Manual_Audit_Flag__c == true;
            //Modified by DigitalAlchemy on 2026/07/01 -- switched to Membership_Id__c (actual PMS payload field); Member_ID__c was dead
            req.membershipNumber = this.requestBody.reservation.Membership_Id__c;
            req.firstName        = this.requestBody.reservation.Guest_First_Name__c;
            req.lastName         = this.requestBody.reservation.Guest_Last_Name__c;
            req.email            = this.requestBody.reservation.Email__c;
            req.emailFormatted   = this.requestBody.reservation.Email_Formatted__c;
            req.phone            = this.requestBody.reservation.Phone_Number__c;
            req.phoneFormatted   = this.requestBody.reservation.Phone_Number_Formatted__c;
            req.guestIdPMS       = this.requestBody.reservation.Guest_Id__c;
            req.hotelId          = this.requestBody.reservation.Property__r.Hotel_Id__c;

            GuestManagementService.ReservationGuestResult matched = GuestManagementService.resolveGuestForReservation(req);

            if (matched.guestId != null) {
                this.requestBody.reservation.Guest__c = matched.guestId;
            }
            if (matched.qualifyReservation) {
                this.requestBody.reservation.Member_Reservation_Qualifications__c = true;
            }

            if(this.requestBody.reservation.Guest__c == null){
                // Step 6.1: No match found — create a new guest and link to the reservation.
                // Overrides the pmsHotelId value from the payload with the value from Property__r.
                // NEED TO CHECK IF Property__r.PMSHotelId__c is ON THE PAYLOAD IN PROD
                this.requestBody.reservation.PMSHotelId__c = this.requestBody.reservation.Property__r.PMSHotelId__c;
                Boolean guestCreated = this.createAndStampGuest();
                if(!guestCreated){
                    if(this.retryCount < MAX_RETRY_ATTEMPTS){
                        this.retryCount++;
                        this.doStampGuest();
                    }else{
                        throw new CustomException('[RESERVATION] Failed to create guest record after '+ this.retryCount +' attempts, rolling back reservation creation. Timestamp: '+ System.now().format());
                    }
                }
            }else{
                // Step 6.2: Guest matched — update contact info and upsert PMS/email records.
                if(matched.isMember){
                    // Member contact data stays authoritative from enrollment/profile channels —
                    // never stamp email/phone on a member account from the reservation path.
                    pmsIds = AccountSelector.selectGuestPMSIds(this.requestBody.reservation.Guest__c);
                }else{
                    //Modified by DigitalAlchemy on 2026/07/15 -- phone tracking per Weber/Fiona: stamp validated phone
                    //only when the matched account has none — a booker phone must never overwrite a real guest phone.
                    Boolean stampPhone = this.requestBody.reservation.Phone_Number__c != null
                        && matched.matchedAccount != null
                        && String.isBlank(matched.matchedAccount.PersonMobilePhone);
                    if(this.requestBody.reservation.Email__c != null || stampPhone){
                        Account thisGuest = new Account(Id = this.requestBody.reservation.Guest__c);
                        if(this.requestBody.reservation.Email__c != null) thisGuest.PersonEmail = this.requestBody.reservation.Email__c;
                        if(stampPhone) thisGuest.PersonMobilePhone = this.requestBody.reservation.Phone_Number__c;
                        DatabaseUtils.updateSObjects(new List<Account>{thisGuest}, false);
                    }
                    if(this.requestBody.reservation.Phone_Number__c != null || this.requestBody.reservation.Original_Phone__c != null){
                        upsertContactPointPhoneRecord(this.requestBody.reservation.Guest__c, false);
                    }
                }

                if(pmsIds.isEmpty() && !matched.foundViaPMSId){
                    upsertGuestPMSIdRecord(!matched.isMember, this.requestBody.reservation.Guest__c, false);
                }

                if(this.requestBody.reservation.Email__c != null || this.requestBody.reservation.Original_Email__c != null){
                    upsertContactPointEmailRecord(this.requestBody.reservation.Guest__c, false);
                }
            }
        }

        // Creates a new guest PersonAccount and stamps Guest__c; rolls back and returns false on failure so the caller can retry.
        private Boolean createAndStampGuest(){
            SavePoint sp = Database.setSavePoint();
            Boolean isSuccess = false;
            try{
                Account guest = new Account(
                    RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
                    FirstName   = this.requestBody.reservation.Guest_First_Name__c,
                    LastName    = this.requestBody.reservation.Guest_Last_Name__c,
                    PersonEmail = this.requestBody.reservation.Email__c,
                    //Modified by DigitalAlchemy on 2026/07/15 -- phone tracking re-enabled per Weber/Fiona: Phone_Number__c is already null here for blacklisted/invalid numbers (doValidatePhoneResult)
                    PersonMobilePhone = this.requestBody.reservation.Phone_Number__c,
                    Guest_Id_PMS__c = this.requestBody.reservation.Guest_Id__c,
                    Hotel_Id__pc = this.requestBody.reservation.Property__r.Hotel_Id__c
                );
                //if(!Test.isRunningTest()){
                    DatabaseUtils.SObjectDmlResults results = DatabaseUtils.insertSObjects(new List<Account>{guest}, false);
                    if(!results.listSObjectsSuccess.isEmpty()){
                        guest.Id = results.listSObjectsSuccess.get(0).Id;
                        upsertGuestPMSIdRecord(true, guest.Id, true);
                        if(this.requestBody.reservation.Email__c != null || this.requestBody.reservation.Original_Email__c != null){
                            upsertContactPointEmailRecord(guest.Id, true);
                        }
                        // Alignment with Fiona and Richard to removed ContactPointPhone since phone number is unsure if from Guest or the Booker
                        //Modified by DigitalAlchemy on 2026/07/15 -- ContactPointPhone tracking re-enabled per Weber/Fiona decision; blacklisted numbers are stored flagged (Is_Blacklisted__c) so matching queries ignore them
                        if(this.requestBody.reservation.Phone_Number__c != null || this.requestBody.reservation.Original_Phone__c != null){
                            upsertContactPointPhoneRecord(guest.Id, true);
                        }
                        this.requestBody.reservation.Guest__c = guest.Id;
                        isSuccess = true;
                    }else{
                        processDmlResultErrors(results, this.requestBody);
                        throw new CustomException('Guest profile creation failed. Errors: '+results.mapSObjectsFailureWithErrors.size()+'. Success: '+results.listSObjectsSuccess.size());
                    }
                //}
            }catch(CustomException e){
                Database.rollback(sp);
                if(this.retryCount > 0){
                    String dmlErrorMsg = e.getMessage();
                    String customErrorMsg = '[RESERVATION] Stamp Guest Failed. Attempt: ' + this.retryCount + ' Timestamp: '+ System.now().format();
                    String stackTrace = 'RETRY_ATTEMPT: '+dmlErrorMsg;
                    ProcessLogResponse errorResponse = handleError('', customErrorMsg, stackTrace, 503);

                    IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('DML-ERROR-RETRY')
                                                    .direction('Inbound')
                                                    .statusCode('503')
                                                    .requestBody(JSON.serialize(this.requestBody))
                                                    .responseBody(JSON.serialize(errorResponse))
                                                    .errorMessage(customErrorMsg)
                                                    .errorStackTrace(stackTrace)
                                                    .build();
                    DatabaseUtils.insertSObjects(new List<IntegrationLog__c>{log}, false);
                }
            }
            return isSuccess;
        }

        // Maps Opera_Event_Name__c to Reservation_Status__c; PMS status takes precedence when it is itself a mapped event name.
        private void doStampReservationStatus(){
            String pmsStatus = this.requestBody.reservation.Reservation_Status__c;
            this.requestBody.reservation.PMSReservationStatus__c = pmsStatus;
            if(this.requestBody.reservation.Opera_Event_Name__c != null ){
                this.requestBody.reservation.Reservation_Status__c = RESEVATION_STATUS_BY_OPERA_EVENT.get(this.requestBody.reservation.Opera_Event_Name__c.toUpperCase() );
                System.debug('Reservation_Status__c init================ :'+this.requestBody.reservation.Reservation_Status__c);
            }
            // PMS status takes precedence — e.g. Opera_Event_Name__c = 'NEW RESERVATION' with Reservation_Status__c = 'CANCELED'
            if(pmsStatus != null && RESEVATION_STATUS_BY_OPERA_EVENT.containsKey(pmsStatus.toUpperCase())){
                this.requestBody.reservation.Reservation_Status__c = RESEVATION_STATUS_BY_OPERA_EVENT.get(pmsStatus.toUpperCase());
            }

            // James Jiang: 2026.11.06, add default if Reservation_Status__c is empty
            // ex: Opera_Event_Name__c = 'ROLLBACKCANCEL' and Reservation_Status__c = 'Reserved'
            if (String.isBlank(this.requestBody.reservation.Reservation_Status__c)) {
                this.requestBody.reservation.Reservation_Status__c = pmsStatus;
            }
        }

        // Sets TransactionEmail__c using the first non-null value in the booking email fallback chain.
        private void doStampTransactionEmail(){
            this.requestBody.reservation.TransactionEmail__c = this.requestBody.reservation.bookingEmailFormatted__c;
            if(this.requestBody.reservation.TransactionEmail__c == null) this.requestBody.reservation.TransactionEmail__c = this.requestBody.reservation.bookingEmail__c;
            if(this.requestBody.reservation.TransactionEmail__c == null) this.requestBody.reservation.TransactionEmail__c = this.requestBody.reservation.Email_Formatted__c;
            if(this.requestBody.reservation.TransactionEmail__c == null) this.requestBody.reservation.TransactionEmail__c = this.requestBody.reservation.Email__c;
        }

        // Resolves all master-data lookups (market code, rate type, room type, payment method, source code, cancellation code) in a single SOQL query.
        private void doStampMasterData(){
            Set<String> allKey = new Set<String>{
                getMarketCodeKey(this.requestBody.reservation,true),
                getMarketCodeKey(this.requestBody.reservation,false),
                getRateTypeKey(this.requestBody.reservation),
                getRoomTypeKey(this.requestBody.reservation),
                getPaymentMethodKey(this.requestBody.reservation),
                getSourceCodeKey(this.requestBody.reservation,true),
                getSourceCodeKey(this.requestBody.reservation,false),
                getCancellationCodeKey(this.requestBody.reservation)
            };
            List<ReservationMasterData__c> masterdatas = ReservationSelector.selectReservationMasterdataByKey(allKey);

            this.masterData = new Map<String, ReservationMasterData__c>();
            for(ReservationMasterData__c eachMaster :masterDatas){
                this.masterData.put(eachMaster.ExternalKey__c , eachMaster);
            }
            if(this.masterData.containsKey(getMarketCodeKey(this.requestBody.reservation ,true))){
                this.requestBody.reservation.MarketCode__c = this.masterData.get(getMarketCodeKey(this.requestBody.reservation,true)).Id;
            }
            if(this.requestBody.reservation.MarketCode__c == null && this.masterData.containsKey(getMarketCodeKey(this.requestBody.reservation,false))){
                this.requestBody.reservation.MarketCode__c = this.masterData.get(getMarketCodeKey(this.requestBody.reservation,false)).Id;
            }
            if(this.masterData.containsKey(getRateTypeKey(this.requestBody.reservation))){
                this.requestBody.reservation.RateType__c = this.masterData.get(getRateTypeKey(this.requestBody.reservation)).Id;
            }
            if(this.masterData.containsKey(getRoomTypeKey(this.requestBody.reservation))){
                this.requestBody.reservation.RoomType__c = this.masterData.get(getRoomTypeKey(this.requestBody.reservation)).Id;
            }
            if(this.masterData.containsKey(getPaymentMethodKey(this.requestBody.reservation))){
                this.requestBody.reservation.PaymentMethod__c = this.masterData.get(getPaymentMethodKey(this.requestBody.reservation)).Id;
            }
            if(this.masterData.containsKey(getSourceCodeKey(this.requestBody.reservation,true) )){
                this.requestBody.reservation.SourceCode__c = this.masterData.get(getSourceCodeKey(this.requestBody.reservation,true) ).Id;
            }
            if(this.requestBody.reservation.SourceCode__c == null && this.masterData.containsKey(getSourceCodeKey(this.requestBody.reservation,false) )){
                this.requestBody.reservation.SourceCode__c = this.masterData.get(getSourceCodeKey(this.requestBody.reservation,false) ).Id;
            }
            if(this.masterData.containsKey(getCancellationCodeKey(this.requestBody.reservation))){
                this.requestBody.reservation.CancellationCodeLookup__c = this.masterData.get(getCancellationCodeKey(this.requestBody.reservation)).Id;
            }
        }

        // 2025.05.26, NTT DATA, revise the qualify logic for WeChat Mini Program Integration project
        // Stamps IsQualifiedStay__c
        //Modified by DigitalAlchemy on 2026/07/15 -- aligned with NTT's merged version running in bg-full/PROD:
        //the check-in/check-out early return was removed there (qualification evaluates on every event);
        //adopting the PROD behaviour so this deploy does not revert NTT's org-side logic.
        private void doCalculateQualifyStay(){
            this.requestBody.reservation.IsQualifiedStay__c = IsQualifiedStay(this.requestBody.reservation);
        }
        /*
        private void doCalculateQualifyStay(){
            Boolean isFoundMarketCode = this.masterData.containsKey(getMarketCodeKey(this.requestBody.reservation,true)) || this.masterData.containsKey(getMarketCodeKey(this.requestBody.reservation,false));
            Boolean isFoundSourceCode = this.masterData.containsKey(getSourceCodeKey(this.requestBody.reservation,true)) || this.masterData.containsKey(getSourceCodeKey(this.requestBody.reservation,false));
            if(isFoundMarketCode && isFoundSourceCode){
                ReservationMasterData__c marketCode = this.masterData.containsKey(getMarketCodeKey(this.requestBody.reservation,true))?this.masterData.get(getMarketCodeKey(this.requestBody.reservation,true)):this.masterData.get(getMarketCodeKey(this.requestBody.reservation,false)) ;
                ReservationMasterData__c sourceCode = this.masterData.containsKey(getSourceCodeKey(this.requestBody.reservation,true))?this.masterData.get(getSourceCodeKey(this.requestBody.reservation,true)):this.masterData.get(getSourceCodeKey(this.requestBody.reservation,false));

                // Added Member_Reservation_Qualifications__c on the Qualification checks as part of the new Process Step 7.
                this.requestBody.reservation.IsQualifiedStay__c = marketCode.IsQualify__c && sourceCode.IsQualify__c && this.requestBody.reservation.Member_Reservation_Qualifications__c;
            }else{
                this.requestBody.reservation.IsQualifiedStay__c = false;
            }
        }
        */

        // Converts line-item totals to USD and stamps TotalUSD__c; stamps TotalUSDVerified__c on check-out, excluding overlapping reservation dates.
        private void doStampTotalUSD(){
            Map<String,Currency__c> converterMap = CurrencySelector.selectLatestCurrencyByCode(new Set<String>{this.requestBody.reservation.Rate_Currency__c });
            Currency__c converter = converterMap.get(this.requestBody.reservation.Rate_Currency__c);
            Decimal totalBeforeConvert = 0;
            Decimal totalNotOverlaspeBeforeConvert = 0;
            if(this.requestBody.reservationDailys == null )return;
            for(Reservation_Line_Item__c item : this.requestBody.reservationDailys){
                totalBeforeConvert = totalBeforeConvert + item.Total_Rate_Before_Tax__c;
                System.debug('item.Reservation_Line_Item_Date__c================ :'+item.Reservation_Line_Item_Date__c);
                System.debug('this.requestBody.reservation.IsQualifiedStay__c================ :'+this.requestBody.reservation.IsQualifiedStay__c);
                System.debug('item.Total_Rate_Before_Tax__c================ :'+item.Total_Rate_Before_Tax__c);
                System.debug('this.overlaspeDate================ :'+JSON.serialize(this.overlaspeDate));
                if(!this.overlaspeDate.contains(item.Reservation_Line_Item_Date__c) && this.requestBody.reservation.IsQualifiedStay__c) totalNotOverlaspeBeforeConvert = totalNotOverlaspeBeforeConvert+item.Total_Rate_Before_Tax__c;
                System.debug('totalNotOverlaspeBeforeConvert  for================ :'+totalNotOverlaspeBeforeConvert);
            }
            if(converter == null || totalBeforeConvert == null) return;
            this.requestBody.reservation.TotalUSD__c = totalBeforeConvert*converter.USD__c;
            this.requestBody.reservation.Total_Rate_Amount__c = totalBeforeConvert;
            System.debug('Reservation_Status__c use================ :'+this.requestBody.reservation.Reservation_Status__c);
            System.debug('Reservation_Status__c totalNotOverlaspeBeforeConvert================ :'+totalNotOverlaspeBeforeConvert);
            System.debug('Reservation_Status__c converter.USD__c================ :'+converter.USD__c);
            if(this.requestBody.reservation.Reservation_Status__c == CHECK_OUT_STATUS ) this.requestBody.reservation.TotalUSDVerified__c = totalNotOverlaspeBeforeConvert*converter.USD__c;

        }

        // Flags IsOTAAddress__c and stamps OTADomain__c when the reservation email matches a configured OTA domain.
        /*
        private void doStampOTAEmail(){
            List<EmailOTA__c> otaEmails = ReservationSelector.selectAllOTADomain();
            Boolean isOTA = false;
            String otaDomain = '';
            for(EmailOTA__c eachOTA :otaEmails){
                String reservationEmail = this.requestBody.reservation.Email__c!=null?this.requestBody.reservation.Email__c:'';
                isOTA = isOTA || reservationEmail.contains(eachOTA.Email__c);
                otaDomain = reservationEmail.contains(eachOTA.Email__c)?eachOTA.Email__c:otaDomain;
            }
            this.requestBody.reservation.IsOTAAddress__c = isOTA;
            this.requestBody.reservation.OTADomain__c   = otaDomain;
        }
        */
        // James Jiang: 2026.11.03, redesign per SF assessment, first round optimization just query EmailOTA__c by domain instead of full table scan
        // 
        // note for future optimization:
        // in the BlackList__c table where Category__c = 'Email Domain', data are sort of duplicate with EmailOTA__c
        // in the doValidateEmailResult(), the OTA logic is processed already based on BlackList__c data
        // and IsOTAAddress__c field is also not needed as there is Bad_Email_Reason__c field already 
        // can we just keep one table?
        // If we really want to keep two tables, BlackList__c just for black list and EmailOTA__c just for OTA
        // and remove doStampOTAEmail(), update doValidateEmailResult()
        private void doStampOTAEmail(){
            // default
            this.requestBody.reservation.IsOTAAddress__c = false;
            this.requestBody.reservation.OTADomain__c   = '';

            // Email__c could be blank already after doValidateEmailResult()
            String reservationEmail = String.isNotBlank(this.requestBody.reservation.Email__c) ? this.requestBody.reservation.Email__c : this.requestBody.reservation.Original_Email__c;
            
            // blank email check
            if (String.isBlank(reservationEmail)) {
                return;
            }

            reservationEmail = reservationEmail.trim().deleteWhitespace();
            if (String.isBlank(reservationEmail)) {
                return;
            }

            // No '@' or nothing after '@'
            Integer atIndex = reservationEmail.lastIndexOf('@');
            if (atIndex == -1 || atIndex == reservationEmail.length() - 1) {
                return;
            }

            // get domain, including @
            String domain = reservationEmail.substring(atIndex).trim().toLowerCase();
            if (String.isBlank(domain)) {
                return;
            }

            // validate against OTA list
            List<EmailOTA__c> lstOTAs = [SELECT Email__c FROM EmailOTA__c WHERE Email__c =:domain];
            if (lstOTAs != null && lstOTAs.size() != 0) {
                this.requestBody.reservation.IsOTAAddress__c = true;
                this.requestBody.reservation.OTADomain__c   = domain;
            }
        }

        // Queries overlapping reservations for the guest and builds overlaspeDate to exclude shared nights from verified totals.
        private void doGetOverlaspeReservation(){
            this.overlaspeReservations = ReservationSelector.selectQualifyReservationOverlaspe(this.requestBody.reservation.Guest__c, this.requestBody.reservation.Arrival_Date__c, this.requestBody.reservation.Departure_Date__c);
            System.debug('Overlaspe Reservation :'+JSON.serialize(this.overlaspeReservations));
            this.overlaspeDate = new Set<Date>();
            for(Reservation__c resv :overlaspeReservations){
                Date startDate = resv.Arrival_Date__c;
                Date endDate = resv.Departure_Date__c;
                for(;startDate < endDate;){
                    overlaspeDate.add(startDate);
                    startDate = startDate.addDays(1);
                }
            }
            System.debug('Overlaspe Date :'+JSON.serialize(overlaspeDate));
        }

        // Applies property-level taxes (fixed and percentage) to each line item and sets TotalRateAfterTax__c.
        private void doStampAfterTax(){
            String hotelId = this.requestBody.reservation.Property__r.Hotel_Id__c;
            List<PropertyTax__c> taxes = PropertySelector.selectPropertyTax(hotelId);

            for(Reservation_Line_Item__c item : this.requestBody.reservationDailys!=null?this.requestBody.reservationDailys:new List<Reservation_Line_Item__c>()){
                Decimal beforeTax = item.Total_Rate_Before_Tax__c;
                Decimal afterTax = beforeTax;
                for(PropertyTax__c eachTax :taxes){
                    if(eachTax.TaxType__c == 'Fix') afterTax = afterTax+eachTax.TaxRate__c;
                    if(eachTax.TaxType__c == 'Percent') afterTax = afterTax+(beforeTax*(eachTax.TaxRate__c)/100);
                    item.isIncludeTax__c = true;
                }
                if(item.isIncludeTax__c) item.TotalRateAfterTax__c = afterTax;
            }
        }

        // Stamps NoOfNights__c (total line items) and NoOfNightsVerified__c (non-overlapping qualified nights, check-out only).
        private void doStampTotalNightStay(){
            Integer numberOfNightNotOverlaspe = 0;
            List<Reservation_Line_Item__c> lineItem = this.requestBody.reservationDailys!=null?this.requestBody.reservationDailys:new List<Reservation_Line_Item__c>();
            for(Reservation_Line_Item__c item : lineItem){
                System.debug('this.overlaspeDate================TotalNight :'+JSON.serialize(this.overlaspeDate));
                System.debug('numberOfNightNotOverlaspe================TotalNight :'+numberOfNightNotOverlaspe);
                if(!this.overlaspeDate.contains(item.Reservation_Line_Item_Date__c) && this.requestBody.reservation.IsQualifiedStay__c) numberOfNightNotOverlaspe = numberOfNightNotOverlaspe+1;
            }
            this.requestBody.reservation.NoOfNights__c = this.requestBody.reservationDailys!=null?this.requestBody.reservationDailys.size():0;
            System.debug('this.requestBody.reservation.NoOfNights__c================TotalNight :'+this.requestBody.reservation.NoOfNights__c);
            if(this.requestBody.reservation.Reservation_Status__c == CHECK_OUT_STATUS) this.requestBody.reservation.NoOfNightsVerified__c = numberOfNightNotOverlaspe;
            System.debug('this.requestBody.reservation.NoOfNightsVerified__c================TotalNight :'+this.requestBody.reservation.NoOfNightsVerified__c);
        }

        // Sums verified nights and spend across all checked-out qualified reservations this year and stamps the totals on the guest Account.
        private void doCalculateTotalAmountAndTotalStay(){
            Boolean isHaveGuestId = this.requestBody.reservation.Guest__c != null;
            if(isHaveGuestId){
                List<Reservation__c> qualifyReservation = ReservationSelector.selectQualifyReservationByAccountIdThisYear(this.requestBody.reservation.Guest__c,this.requestBody.reservation.combinedKey__c);
                Integer totalStay = 0;
                Decimal totalSpent = 0;

                for(Reservation__c eachReservation : qualifyReservation){
                    if(eachReservation.Reservation_Status__c == 'Checked Out'){
                        totalStay   = totalStay += Integer.valueOf(eachReservation.NoOfNightsVerified__c!=null?eachReservation.NoOfNightsVerified__c:0);
                        totalSpent  = totalSpent += eachReservation.TotalUSDVerified__c!=null?eachReservation.TotalUSDVerified__c:0;
                    }
                }
                if(this.requestBody.reservation.IsQualifiedStay__c){
                    totalStay   = totalStay += Integer.valueOf(this.requestBody.reservation.NoOfNightsVerified__c!=null?this.requestBody.reservation.NoOfNightsVerified__c:0);
                    totalSpent  = totalSpent += this.requestBody.reservation.TotalUSDVerified__c!= null ? this.requestBody.reservation.TotalUSDVerified__c:0;
                }

                Account thisGuest = AccountSelector.selectAccountById(this.requestBody.reservation.Guest__c);
                thisGuest.Spend_Amount__c = totalSpent > 0 ? totalSpent : thisGuest.Spend_Amount__c != null ? thisGuest.Spend_Amount__c : 0;
                thisGuest.Number_of_Stays__c = totalStay > 0 ? totalStay : thisGuest.Number_of_Stays__c != null ? thisGuest.Number_of_Stays__c : 0;
                this.guestRecord = thisGuest;

                // add logic to stamp last
                if(this.requestBody?.reservation?.Departure_Date__c != null ) this.guestRecord.Last_Stay_Date__c = this.requestBody?.reservation?.Departure_Date__c;
                if(this.requestBody?.reservation?.Property__r?.Hotel_Id__c != null) this.guestRecord.Last_Stay_Property_Code__c = this.requestBody?.reservation?.Property__r?.Hotel_Id__c;
            }
        }

        // Issues Vouchers for the member's eligible tier benefits when the stay is qualified and the property has the required facilities.
        private void doCreateVoucher(){
            //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber): skip when this
            //reservation's set was already issued (by a prior event or by member activation); the flag is reset
            //only on reservation cancellation (doStampValue), after doCancelledVouchers revokes the set
            if(this.instantPerkAlreadyIssued){
                System.debug('doCreateVoucher skipped: Instant_Perk_Vouchers_Issued__c already true for ' + this.requestBody.reservation.combinedKey__c);
                return;
            }
            // get current member with tier
            if(!this.requestBody.reservation.IsQualifiedStay__c) return;
            System.debug('member guest id : '+ this.requestBody.reservation.Guest__c);
            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(this.requestBody.reservation.Guest__c);
            System.debug('member '+ member);
            if(member.Id == null) return;
            // query eligible voucher by tier
            Set<Id> tierIds = new Set<Id>{member.Loyalty_Member_Tier.get(0).LoyaltyTierId};
            List<LoyaltyTierBenefit> tierBenefits = LoyaltyMembershipSelector.selectEligibleTierBenefit(tierIds);
            Set<Id> benefitIds = new Set<Id>();
            Set<String> voucherNames = new Set<String>();
            List<LoyaltyTierBenefit> scopeBenefits = new List<LoyaltyTierBenefit>();
            for(LoyaltyTierBenefit  tierBenefit:tierBenefits){
                if(tierBenefit.Benefit.IssueBy__c == 'MemberStay'){
                    benefitIds.add(tierBenefit.BenefitId);
                    scopeBenefits.add(tierBenefit);
                    voucherNames.add(tierBenefit.Benefit.VoucherName__c);
                }
            }
            // get voucher definition
            List<VoucherDefinition> voucherDefinitions = LoyaltyMembershipSelector.selectVoucherDefinitionByName(voucherNames);
            Map<String, VoucherDefinition> voucherDefinitionByName = new Map<String, VoucherDefinition>();
            for(voucherDefinition eachV : voucherDefinitions){
                voucherDefinitionByName.put(eachV.Name ,eachV);
            }

            // get facility require by each benefit
            Map<Id, List<BenefitFacility__c>> facilityRequired = new Map<Id, List<BenefitFacility__c>>();
            List<BenefitFacility__c> benefitFacilities = LoyaltyMembershipSelector.selectBenefitFacility(benefitIds);
            for(BenefitFacility__c eachFacility: benefitFacilities){
                if(facilityRequired.containsKey(eachFacility.Benefit__c)){
                    facilityRequired.get(eachFacility.Benefit__c).add(eachFacility);
                }else{
                    facilityRequired.put(eachFacility.Benefit__c, new List<BenefitFacility__c>{eachFacility});
                }
            }

            // query property with facility
            List<PropertyFacility__c> facilityAvailable = PropertySelector.selectAvailableFacilityByHotelId(new Set<String>{ this.requestBody.reservation.Property__r.Hotel_Id__c});
            Map<String, Set<String>> facilityAvailableByPropertyName = new Map<String, Set<String>>();
            for(PropertyFacility__c facility :facilityAvailable){
                if(facilityAvailableByPropertyName.containsKey(facility.Property__r.Hotel_Id__c)){
                    facilityAvailableByPropertyName.get(facility.Property__r.Hotel_Id__c).add(facility.FacilityName__c);
                }else{
                    facilityAvailableByPropertyName.put(facility.Property__r.Hotel_Id__c, new Set<String>{facility.FacilityName__c});
                }
            }
            // prep data done
            System.debug('Request 2 : '+JSON.serialize(new Map<String, Object>{
                'member' => member,
                'voucherDefinitionByName' => voucherDefinitionByName,
                'facilityRequired' => facilityRequired,
                'facilityAvailableByPropertyName' => facilityAvailableByPropertyName,
                'scopeBenefits' => scopeBenefits
            }));
            this.vouchers = new List<Voucher>();
            for(LoyaltyTierBenefit benefit:scopeBenefits){
                Boolean isHaveAllFacility = true;
                Boolean isFoundVoucherDefinition = voucherDefinitionByName.containsKey(benefit.Benefit.VoucherName__c);
                Boolean isNotPassDepartureDate = this.requestBody.reservation.Departure_Date__c != null && this.requestBody.reservation.Departure_Date__c > System.Today();

                for(BenefitFacility__c requireFacility : facilityRequired.containsKey(benefit.Id)?facilityRequired.get(benefit.Id):new List<BenefitFacility__c>() ){
                    isHaveAllFacility = isHaveAllFacility && !facilityAvailableByPropertyName.get(this.requestBody.reservation.Property__r.Hotel_Id__c).contains(requireFacility.FacilityName__c);
                }
                System.debug('data '+ isHaveAllFacility +' : '+ isFoundVoucherDefinition );
                if(isHaveAllFacility && isFoundVoucherDefinition ){
                    Integer numberOfVoucher = 0;
                    if(benefit.Benefit.NoOfVoucherType__c == 'Fixed'){
                        numberOfVoucher = Integer.valueOf(benefit.Benefit.NoOfVoucherFixed__c);
                    }else if(benefit.Benefit.NoOfVoucherType__c == 'Dynamic' && benefit.Benefit.NoOfVoucherProcessBy__c == 'NoOfNightStay'){
                        // numberOfVoucher = Integer.valueOf(this.requestBody.reservation.NoOfNights__c);
                        numberOfVoucher = Integer.valueOf(this.requestBody.reservation.Adult_Count__c+this.requestBody.reservation.Child_Count__c);
                    }else if(benefit.Benefit.NoOfVoucherType__c == 'Dynamic' && benefit.Benefit.NoOfVoucherProcessBy__c == 'MemberTierLevel'){
                        numberOfVoucher = Integer.valueOf(benefit.NoOfVouchers__c);
                    }
                    System.debug('data '+ numberOfVoucher);

                    for(Integer i=0;i<numberOfVoucher;i++){
                        this.vouchers.add(new Voucher(
                            ContactId = member.ContactId,
                            EffectiveDate = this.requestBody.reservation.Arrival_Date__c,
                            ExpirationDate = this.requestBody.reservation.Departure_Date__c.addDays(1),
                            LoyaltyProgramMemberId = member.Id,
                            VoucherDefinitionId = voucherDefinitionByName.get(benefit.Benefit.VoucherName__c).Id
                        ));
                    }
                }
            }
            //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber): vouchers were
            //created for this reservation, so flag it; persists via the doDMLReservation upsert so the member-
            //activation path (VoucherCreationByReservation) and any repeated check-in event both skip it
            if(!this.vouchers.isEmpty()){
                this.requestBody.reservation.Instant_Perk_Vouchers_Issued__c = true;
            }
        }

        // ─── DML ─────────────────────────────────────────────────────────────────

        // Runs all DML steps in dependency order: reservation → line items → guest → vouchers → cancellations.
        private void doDML(){
            this.doDMLReservation();
            this.doDMLReservationLineItem();
            this.doDMLGuest();
            this.doDMLVouchers();
            this.doCancelledVouchers();
        }

        // Upserts Reservation__c by combinedKey__c; on DUPLICATE_VALUE falls back to update; on any other error throws CustomException to abort the transaction.
        private void doDMLReservation(){
            System.debug('DML Reservation : '+JSON.serialize(this.requestBody.reservation));
            this.requestBody.reservation.Property__c = this.requestBody.reservation.Property__r.Id;
            this.requestBody.reservation.Property__r = null;
            Schema.SObjectField keyField = Reservation__c.combinedKey__c.getDescribe().getSObjectField();
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(new List<Reservation__c>{this.requestBody.reservation}, false, keyField);
            if(!results.mapSObjectsFailureWithErrors.isEmpty()){
                this.requestBody.reservation.Id = processDmlResultErrors(results, this.requestBody);

                if(this.requestBody.reservation.Id != null){
                    DatabaseUtils.updateSObjects(new List<Reservation__c>{this.requestBody.reservation}, false);
                } else {
                    //Modified by DigitalAlchemy on 2026/07/03 -- throw on non-recoverable upsert error to abort transaction and prevent doCancelledVouchers from running with null reservation ID
                    throw new CustomException('[RESERVATION] Reservation upsert failed with a non-recoverable error. Transaction aborted to prevent unintended voucher cancellation. See IntegrationLog__c for details. Timestamp: '+ System.now().format());
                }
            }else{
                this.requestBody.reservation = (Reservation__c) results.listSObjectsSuccess.get(0);
            }
        }

        /*
        // Deletes existing line items for the reservation then re-inserts the incoming set; skipped in test context.
        private void doDMLReservationLineItem(){
            List<Reservation_Line_Item__c> existLineItem = [SELECT Id From Reservation_Line_Item__c WHERE Reservation__c =:this.requestBody.reservation.Id ];
            if(!existLineItem.isEmpty()){
                DatabaseUtils.SObjectDmlResults results = DatabaseUtils.deleteSObjects(existLineItem, false);
            }
            if(this.requestBody.reservationDailys == null ) this.requestBody.reservationDailys = new List<Reservation_Line_Item__c>();
            for(Reservation_Line_Item__c dailyItem : this.requestBody.reservationDailys){
                dailyItem.Reservation__c = this.requestBody.reservation.Id;
            }
            if(!System.Test.isRunningTest()&& !this.requestBody.reservationDailys.isEmpty()){
                DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(this.requestBody.reservationDailys, false, Reservation_Line_Item__c.Combined_Key__c.getDescribe().getSObjectField());
            }
        }
        */
        // James Jiang: do sync instead of delete all then insert all, per SF assessment
        private void doDMLReservationLineItem(){
            // existing line items
            Map<String, Reservation_Line_Item__c> existLineItem = new Map<String, Reservation_Line_Item__c>();
            for (Reservation_Line_Item__c resLn : [SELECT Id, Combined_Key__c From Reservation_Line_Item__c WHERE Reservation__c =:this.requestBody.reservation.Id ]) {
                existLineItem.put(resLn.Combined_Key__c, resLn);
            }

            // request line items
            Map<String, Reservation_Line_Item__c> requestLineItem = new Map<String, Reservation_Line_Item__c>();
            if (this.requestBody.reservationDailys != null) {
                for(Reservation_Line_Item__c dailyItem : this.requestBody.reservationDailys) {
                    dailyItem.Reservation__c = this.requestBody.reservation.Id;
                    requestLineItem.put(dailyItem.Combined_Key__c, dailyItem);
                }
            }

            // delete list, matching by Combined_Key__c
            List<Reservation_Line_Item__c> deleteList = new List<Reservation_Line_Item__c>();
            for (String combKey : existLineItem.keySet()) {
                if (!requestLineItem.containsKey(combKey)) {
                    deleteList.add(existLineItem.get(combKey));
                }
            }
            if (!deleteList.isEmpty()) {
                DatabaseUtils.deleteSObjects(deleteList, true);
                Database.emptyRecycleBin(deleteList);
            }

            if (this.requestBody.reservationDailys != null && !this.requestBody.reservationDailys.isEmpty()) {
                DatabaseUtils.upsertSObjects(this.requestBody.reservationDailys, true, Reservation_Line_Item__c.Combined_Key__c.getDescribe().getSObjectField());
            }
        }

        // Updates the guest Account totals (spend, nights, last stay) when populated; skipped in test context.
        private void doDMLGuest(){
            if(!System.Test.isRunningTest() && this.guestRecord!=null&&this.guestRecord.Id != null) DatabaseUtils.updateSObjects(new List<Account>{this.guestRecord}, false);
        }

        // Links each issued voucher to the reservation and inserts them; skipped in test context.
        private void doDMLVouchers(){
            for(Voucher eachVoucher :this.vouchers){
                eachVoucher.Reservation__c = this.requestBody.reservation.Id;
            }
            if(!System.Test.isRunningTest() && !this.vouchers.isEmpty()) DatabaseUtils.insertSObjects(this.vouchers, false);
        }

        // Cancels all Issued vouchers linked to this reservation when the event is a cancellation; skipped in test context.
        @TestVisible
        private void doCancelledVouchers(){
            if(this.requestBody.reservation.Reservation_Status__c == this.CANCEL_STATUS){
                if(this.requestBody.reservation.Id == null){
                    //Modified by DigitalAlchemy on 2026/07/22 -- defence-in-depth guard: never resolve
                    //linked vouchers from a null reservation Id, even if a future regression removes
                    //or weakens the doDMLReservation() abort-on-failure guard
                    System.debug(LoggingLevel.ERROR, '[RESERVATION] doCancelledVouchers skipped: reservation Id is null.');
                    return;
                }
                List<Voucher> voucherToBeCancel = VoucherSelector.selectVoucherByReservationIds(new Set<Id>{this.requestBody.reservation.Id});
                List<Voucher> toBeUpdate = new List<Voucher>();
                for(Voucher eachVoucher :voucherToBeCancel){
                    if(eachVoucher.Status == VoucherConstants.STATUS_ISSUED){
                        eachVoucher.Status = VoucherConstants.STATUS_CANCELLED;
                        eachVoucher.CancellationReason__c = VoucherConstants.CANCELLATION_REASON_RESERVATION_CANCELLED;
                        toBeUpdate.add(eachVoucher);
                    }
                }
                if(!Test.isRunningTest() && !toBeUpdate.isEmpty()) DatabaseUtils.updateSObjects(toBeUpdate, false);
            }
        }

        // ─── Qualification Helpers ────────────────────────────────────────────────

        /**
        * @description: 20260526, NTT DATA add for WeChat Mini Program (WMP) Project, revised qualify criteria (all should meet):
            1. (new) check-in or check-out date >= 2026/7/15 (project release date) - apply for WMP booking only (Source Code：SNW)
            2. (new) check-in or check-out date >= member enrollment date
            3. (new) check-in or check-out date >= hotel enrollment date
            4. (new) Rate Plan Code
            5. (as-is) Source code & Marketing Code & Member Reservation
        */
        // Returns true when all qualification criteria are met (member flag, project release, market/source/rate codes, and enrollment dates).
        private Boolean IsQualifiedStay(Reservation__c reservation) {
            return isMemberReservation(reservation)
                    && isAfterProjectRelease(reservation)
                    && isMarketCodeQualify(reservation)
                    && isSourceCodeQualify(reservation)
                    && isRatePlanCodeQualify(reservation)
                    && isAfterMemberEnrollment(reservation)
                    && isAfterHotelEnrollment(reservation);
        }

        // Compares the reservation's check-in/check-out dates against a target date (true when either is on/after it).
        // Adopted 2026/07/15 from NTT's merged version running in bg-full/PROD — replaces the System.Today() comparisons.
        private Boolean compareCheckInOutDate(Reservation__c reservation, Date targetDate) {
            if (reservation.Arrival_Date__c != null && targetDate != null && reservation.Arrival_Date__c >= targetDate) {
                return true;
            } else if (reservation.Departure_Date__c != null && targetDate != null && reservation.Departure_Date__c >= targetDate) {
                return true;
            }
            return false;
        }

        // Compares the reservation's check-in/check-out dates against onboard and offboard.
        private Boolean compareCheckOnOffBoardDate(Reservation__c reservation, Date onboardDate, Date offboardDate) {
            if (reservation == null || onboardDate == null) {
                return false;
            }
            Date ci = reservation.Arrival_Date__c;      // Check-in
            Date co = reservation.Departure_Date__c;    // Check-out

            if (ci == null || co == null) {
                return false;
            }

            if (!(ci < co)) {
                return false;
            }

            Boolean offboardingValid = (offboardDate == null) || (offboardDate >= ci);

            return onboardDate <= ci && offboardingValid;
        }

        // check-in or check-out date >= 2026/7/15 (project release date) - apply for WMP booking only (Source Code：SNW)
        private Boolean isAfterProjectRelease(Reservation__c reservation) {
            System.debug('isAfterProjectRelease, reservation.Source_Code__c : ' + reservation.Source_Code__c);
            System_Parameter__mdt params = System_Parameter__mdt.getInstance('Default');
            System.debug('isAfterProjectRelease, params.WMP_Booking_Source_Code__c : ' + params.WMP_Booking_Source_Code__c);
            System.debug('isAfterProjectRelease, params.WMP_Release_Date__c : ' + params.WMP_Release_Date__c);
            if (reservation.Source_Code__c == params.WMP_Booking_Source_Code__c) {
                return compareCheckInOutDate(reservation, params.WMP_Release_Date__c);
            }
            return true;
        }

        // check-in or check-out date >= member enrollment date
        private Boolean isAfterMemberEnrollment(Reservation__c reservation) {
            if (String.isBlank(reservation.Guest__c)) {
                return false;
            }

            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(reservation.Guest__c);
            if (member == null || member.Id == null || member.EnrollmentDate == null) {
                return false;
            }
            System.debug('isAfterMemberEnrollment, member.EnrollmentDate : ' + member.EnrollmentDate);
            return compareCheckInOutDate(reservation, member.EnrollmentDate);
        }

        // check-in or check-out date >= hotel enrollment date
        private Boolean isAfterHotelEnrollment(Reservation__c reservation) {
            if (String.isBlank(reservation.Property__r.Hotel_Id__c)) {
                return false;
            }

            Property__c hotel = PropertySelector.selectPropertyByHotelId(reservation.Property__r.Hotel_Id__c);
            if (hotel == null || hotel.Id == null || hotel.Onboarding_Date__c == null) {
                return false;
            }
            System.debug('isAfterHotelEnrollment, hotel.Onboarding_Date__c : ' + hotel.Onboarding_Date__c);
            System.debug('isAfterHotelEnrollment, hotel.Offboarding_Date__c : ' + hotel.Offboarding_Date__c);
            // return compareCheckInOutDate(reservation, hotel.Onboarding_Date__c);
            return compareCheckOnOffBoardDate(reservation, hotel.Onboarding_Date__c, hotel.Offboarding_Date__c);
        }

        // market code — checks hotel-specific key first, falls back to wildcard (no hotel) key
        private Boolean isMarketCodeQualify(Reservation__c reservation) {
            String hotelMarketCodeKey = getMarketCodeKey(this.requestBody.reservation, true);
            String wildcardsMarketCodeKey = getMarketCodeKey(this.requestBody.reservation, false);

            Boolean isFoundMarketCode = this.masterData.containsKey(hotelMarketCodeKey)
                     || this.masterData.containsKey(wildcardsMarketCodeKey);

            if (isFoundMarketCode) {
                ReservationMasterData__c marketCode = this.masterData.containsKey(hotelMarketCodeKey) ? this.masterData.get(hotelMarketCodeKey) : this.masterData.get(wildcardsMarketCodeKey);
                System.debug('isMarketCodeQualify, marketCode.IsQualify__c : ' + marketCode.IsQualify__c);
                return marketCode.IsQualify__c;
            } else {
                return false;
            }
        }

        // source code — checks hotel-specific key first, falls back to wildcard (no hotel) key
        private Boolean isSourceCodeQualify(Reservation__c reservation) {
            String hotelSourceCodeKey = getSourceCodeKey(this.requestBody.reservation, true);
            String wildcardsSourceCodeKey = getSourceCodeKey(this.requestBody.reservation, false);

            Boolean isFoundSourceCode = this.masterData.containsKey(hotelSourceCodeKey)
                                    || this.masterData.containsKey(wildcardsSourceCodeKey);

            if (isFoundSourceCode) {
                ReservationMasterData__c sourceCode = this.masterData.containsKey(hotelSourceCodeKey) ? this.masterData.get(hotelSourceCodeKey) : this.masterData.get(wildcardsSourceCodeKey);
                System.debug('isSourceCodeQualify, sourceCode.IsQualify__c : ' + sourceCode.IsQualify__c);
                return sourceCode.IsQualify__c;
            } else {
                return false;
            }
        }

        // rate plan code — null/blank bypasses the check and is treated as qualified; checks against System_Parameter__mdt unqualified list
        private Boolean isRatePlanCodeQualify(Reservation__c reservation) {
            // null is bypassed and considered as qualified
            String ratePlanCode = reservation.Rate_Plan_Code__c;
            System.debug('isRatePlanCodeQualify, reservation.Rate_Plan_Code__c : ' + ratePlanCode);
            if (String.isBlank(ratePlanCode)) {
                return true;
            }

            // check against predefined unqualified list
            String unqualifiedRatePlanCodes = System_Parameter__mdt.getInstance('Default').Unqualified_RatePlanCode__c;
            System.debug('isRatePlanCodeQualify, params.Unqualified_RatePlanCode__c : ' + unqualifiedRatePlanCodes);
            if (String.isBlank(unqualifiedRatePlanCodes)) {
                return true;
            }

            for (String unqualified : unqualifiedRatePlanCodes.split(',')) {
                unqualified = unqualified.trim();
                if (ratePlanCode == unqualified) {
                    return false;
                }
            }
            return true;
        }

        // Returns true when Member_Reservation_Qualifications__c is set (stamped by GuestManagementService on member match).
        private Boolean isMemberReservation(Reservation__c reservation) {
            System.debug('isMemberReservation, reservation.Member_Reservation_Qualifications__c : ' + reservation.Member_Reservation_Qualifications__c);
            return reservation.Member_Reservation_Qualifications__c;
        }

        // ─── Key Builders ─────────────────────────────────────────────────────────

        // Builds the ExternalKey__c value for a RateType master-data lookup.
        private String getRateTypeKey(Reservation__c reservation){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'RateType',
                            reservation.Property__r.Hotel_Id__c,
                            reservation.Rate_Plan_Code__c
                        });
        }

        // Builds the ExternalKey__c value for a MarketCode master-data lookup; isCountProperty=true scopes the key to a specific hotel.
        private String getMarketCodeKey(Reservation__c reservation,Boolean isCountProperty){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'MarketCode',
                            (isCountProperty)?reservation.Property__r.Hotel_Id__c:'',
                            reservation.Market_Code__c
                        });
        }

        // Builds the ExternalKey__c value for a RoomType master-data lookup.
        private String getRoomTypeKey(Reservation__c reservation){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'RoomType',
                            reservation.Property__r.Hotel_Id__c,
                            reservation.Room_Type__c
                        });
        }

        // Builds the ExternalKey__c value for a PaymentMethod master-data lookup (hotel-agnostic).
        private String getPaymentMethodKey(Reservation__c reservation){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'PaymentMethod',
                            '',
                            reservation.Payment_Method__c
                        });
        }

        // Builds the ExternalKey__c value for a SourceCode master-data lookup; isCountProperty=true scopes the key to a specific hotel.
        private String getSourceCodeKey(Reservation__c reservation,Boolean isCountProperty){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'SourceCode',
                            (isCountProperty)?reservation.Property__r.Hotel_Id__c:'',
                            reservation.Source_Code__c
                        });
        }

        // Builds the ExternalKey__c value for a CancellationCode master-data lookup (hotel-agnostic).
        private String getCancellationCodeKey(Reservation__c reservation){
            return String.format('{0}_{1}_{2}', new List<String>{
                            'CancellationCode',
                            '',
                            reservation.CancellationCode__c
                        });
        }

        // ─── Private Helpers ─────────────────────────────────────────────────────

        // Upserts or inserts a GuestPMSId__c record; withRollback=true throws on collision so createAndStampGuest can roll back the guest insert.
        private void upsertGuestPMSIdRecord(Boolean isGuest, String accountId, Boolean withRollback){
            String key = this.requestBody.reservation.Property__r.Hotel_Id__c+'_'+this.requestBody.reservation.Guest_Id__c;
            String childId = isGuest ? key + GUEST_PMS_ID_KEY_SUFFIX : key;

            // Query both key and key+_GST so the existing record is found regardless of whether
            // it was previously created as a guest or member, preventing a duplicate _GST record.
            // selectNonMemberGuestPMSIds guards against accidentally matching a Banyan member's PMS record.
            List<GuestPMSId__c> existingGuestPMSId = isGuest
                ? AccountSelector.selectNonMemberGuestPMSIds(new Set<String>{key, key + GUEST_PMS_ID_KEY_SUFFIX})
                : AccountSelector.selectGuestPMSIds(new Set<String>{childId});
            GuestPMSId__c guestPMSId = new GuestPMSId__c(
                ChildId__c = childId,
                ParentId__c = key,
                CombineId__c = key+childId,
                UnifyId__c = key+childId,
                isPrimary__c = true
            );
            if(!existingGuestPMSId.isEmpty()){
                if(withRollback){
                    throw new CustomException('Existing GuestPMSId found, record Id: '+existingGuestPMSId.get(0).Id+'. Guest profile creation need to roll back. Timestamp: '+ System.now().format());
                }else{
                    guestPMSId.Id = existingGuestPMSId.get(0).Id;
                    DatabaseUtils.updateSObjects(new List<GuestPMSId__c>{guestPMSId}, false);
                }
            }else{
                guestPMSId.Account__c = accountId;
                DatabaseUtils.SObjectDmlResults results = DatabaseUtils.insertSObjects(new List<GuestPMSId__c>{guestPMSId}, false);

                if(!results.mapSObjectsFailureWithErrors.isEmpty()){
                    String existingRecordId = processDmlResultErrors(results, this.requestBody);
                    if(withRollback && existingRecordId != null){
                        throw new CustomException('GuestPMSId insert failed due to existing GuestPMSId found, record Id: '+existingRecordId+'. Guest profile creation need to roll back. Timestamp: '+ System.now().format());
                    }else{
                        guestPMSId.Id = existingRecordId;
                        DatabaseUtils.updateSObjects(new List<GuestPMSId__c>{guestPMSId}, false);
                    }
                }
            }


            // GuestPMSId__c guestPMSId = new GuestPMSId__c(
            //     Account__c = accountId,
            //     ChildId__c = childId,
            //     ParentId__c = key,
            //     CombineId__c = key+childId,
            //     UnifyId__c = key+childId,
            //     isPrimary__c = true
            // );
            // Schema.SObjectField keyField = GuestPMSId__c.CombineId__c.getDescribe().getSObjectField();
            // DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(new List<GuestPMSId__c>{guestPMSId}, false, keyField);

            // if(!results.mapSObjectsFailureWithErrors.isEmpty()){
            //     guestPMSId.Id = processDmlResultErrors(results, this.requestBody);

            //     if(withRollback && guestPMSId.Id != null){
            //         throw new CustomException('GuestPMSId upsert failed, rolling back. Timestamp: '+ System.now().format());
            //     }

            //     if(guestPMSId.Id != null){
            //         DatabaseUtils.updateSObjects(new List<GuestPMSId__c>{guestPMSId}, false);
            //     }
            // }
        }

        // Upserts a ContactPointEmail keyed by UniqueKey__c; uses Original_Email__c for blacklisted addresses and flags Is_Blacklisted__c accordingly.
        private void upsertContactPointEmailRecord(String accountId, Boolean withRollback){
            Boolean isBlacklistedEmail = false;
            if(this.requestBody.reservation.Original_Email__c != null){
                isBlacklistedEmail = true;
            }

            String emailAddress = isBlacklistedEmail ? this.requestBody.reservation.Original_Email__c : this.requestBody.reservation.Email__c;
            ContactPointEmail cpe = new ContactPointEmail(
                ParentId = accountId,
                EmailAddress = emailAddress,
                UniqueKey__c = String.format('{0}-{1}',new List<String>{accountId,emailAddress}),
                Is_Blacklisted__c = isBlacklistedEmail
            );
            Schema.SObjectField keyField = ContactPointEmail.UniqueKey__c.getDescribe().getSObjectField();
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(new List<ContactPointEmail>{cpe}, false, keyField);
            if(!results.mapSObjectsFailureWithErrors.isEmpty()){
                cpe.Id = processDmlResultErrors(results, this.requestBody);

                if(withRollback && cpe.Id != null){
                    throw new CustomException('ContactPointEmail upsert failed, rolling back. Timestamp: '+ System.now().format());
                }

                if(cpe.Id != null){
                    update cpe;
                }
            }
        }

        // Upserts a ContactPointPhone keyed by UniqueKey__c; mirrors upsertContactPointEmailRecord.
        // Uses Original_Phone__c for blacklisted/invalid-length numbers and flags Is_Blacklisted__c
        // so matching queries (which filter Is_Blacklisted__c = false) ignore them.
        // Added by DigitalAlchemy on 2026/07/15 -- phone tracking re-enabled per Weber/Fiona decision.
        private void upsertContactPointPhoneRecord(String accountId, Boolean withRollback){
            Boolean isBlacklistedPhone = false;
            if(this.requestBody.reservation.Original_Phone__c != null){
                isBlacklistedPhone = true;
            }

            String phoneNumber = isBlacklistedPhone ? this.requestBody.reservation.Original_Phone__c : this.requestBody.reservation.Phone_Number__c;
            ContactPointPhone cpp = new ContactPointPhone(
                ParentId = accountId,
                TelephoneNumber = phoneNumber,
                PhoneNumberFormattedResult__c = this.requestBody.reservation.Phone_Number_Formatted_Result__c,
                UniqueKey__c = String.format('{0}-{1}',new List<String>{accountId,phoneNumber}),
                Is_Blacklisted__c = isBlacklistedPhone
            );
            Schema.SObjectField keyField = ContactPointPhone.UniqueKey__c.getDescribe().getSObjectField();
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(new List<ContactPointPhone>{cpp}, false, keyField);
            if(!results.mapSObjectsFailureWithErrors.isEmpty()){
                cpp.Id = processDmlResultErrors(results, this.requestBody);

                if(withRollback && cpp.Id != null){
                    throw new CustomException('ContactPointPhone upsert failed, rolling back. Timestamp: '+ System.now().format());
                }

                if(cpp.Id != null){
                    DatabaseUtils.updateSObjects(new List<ContactPointPhone>{cpp}, false);
                }
            }
        }

        // Logs DML errors to IntegrationLog__c; returns the duplicate record Id for DUPLICATE_VALUE errors (caller uses it to fall back to update), or null for all other error types.
        private String processDmlResultErrors(DatabaseUtils.SObjectDmlResults dmlResults, ReservationRequest requestBody){
            String dupeRecordId = null;
            List<IntegrationLog__c> logsToInsert = new List<IntegrationLog__c>();
            /* If we got any errors */
            if (dmlResults != null && !dmlResults.mapSObjectsFailureWithErrors.isEmpty()) {
                for (SObject sOBj : dmlResults.mapSObjectsFailureWithErrors.keySet()) {
                    for(Database.Error databaseError: dmlResults.mapSObjectsFailureWithErrors.get(sOBj)){
                        String dmlErrorMsg = databaseError.getMessage();
                        String stackTrace = databaseError.getStatusCode()+': '+dmlErrorMsg;

                        if (databaseError.getStatusCode() == System.StatusCode.DUPLICATE_VALUE) {
                            // Handle duplicate specifically
                            dupeRecordId = dmlErrorMsg.substringAfter('duplicates value on record with id: ');
                            String customErrorMsg = '[RESERVATION] '+sOBj.getSObjectType().getDescribe().getName()+' tried to do upsert but failed due to duplicate error, record id: ' + dupeRecordId +'. Update will be performed instead of upsert. See details below of the record: '+sObj+'. Timestamp: '+ System.now().format();
                            ProcessLogResponse errorResponse = handleError(dupeRecordId, customErrorMsg, stackTrace, 503);

                            IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('DML-ERROR')
                                                        .direction('Inbound')
                                                        .statusCode('503')
                                                        .requestBody(JSON.serialize(requestBody))
                                                        .responseBody(JSON.serialize(errorResponse))
                                                        .errorMessage(customErrorMsg)
                                                        .errorStackTrace(stackTrace)
                                                        .build();
                            logsToInsert.add(log);
                        }else{
                            // Handle other errors
                            String customErrorMsg = '[RESERVATION] '+sOBj.getSObjectType().getDescribe().getName()+' tried to do upsert but failed due to error: ' + dmlErrorMsg +'. See details below of the record: '+sObj+'. Timestamp: '+ System.now().format();
                            ProcessLogResponse errorResponse = handleError(null, customErrorMsg, stackTrace, 503);

                            IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('DML-ERROR')
                                                        .direction('Inbound')
                                                        .statusCode('503')
                                                        .requestBody(JSON.serialize(requestBody))
                                                        .responseBody(JSON.serialize(errorResponse))
                                                        .errorMessage(customErrorMsg)
                                                        .errorStackTrace(stackTrace)
                                                        .build();
                            logsToInsert.add(log);
                        }
                    }
                }
            }
            if(!logsToInsert.isEmpty()){
                DatabaseUtils.insertSObjects(logsToInsert, false);
            }
            return dupeRecordId;
        }

        // Exposed for testing: allows unit tests to invoke processDmlResultErrors deterministically.
        @TestVisible
        public String test_invokeProcessDmlResultErrors(DatabaseUtils.SObjectDmlResults dmlResults, ReservationRequest requestBody){
            // Create a transient ReservationCreation to reuse the instance method logic
            ReservationCreation rc = new ReservationCreation(requestBody);
            return rc.processDmlResultErrors(dmlResults, requestBody);
        }

        // Builds an internal ProcessLogResponse for error logging within DML handlers.
        private ProcessLogResponse handleError(String dupeRecordId, String message, String stackTrace, Integer statusCode){
            ProcessLogResponse resp = new ProcessLogResponse();
            resp.id = dupeRecordId;
            resp.success = false;
            resp.errors = new List<String>{message};
            resp.stackTrace = stackTrace;
            return resp;
        }
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /** Internal response envelope used by DML error-handling methods within ReservationCreation. */
    public class ProcessLogResponse{
        /** Duplicate record Id when the error was DUPLICATE_VALUE; null for all other error types. */
        public String id;
        /** Always false — this class is only constructed on error paths. */
        public Boolean success;
        /** Error messages captured from DML failures. */
        public List<String> errors;
        /** Raw status code and message string written as the stack trace in IntegrationLog__c. */
        public String stackTrace;
    }

    /** Inbound payload wrapper passed into ReservationCreation and returned by getResult(). */
    public class ReservationRequest{
        /** The Reservation__c record being created or updated. */
        public Reservation__c   reservation;
        /** PMS hotel ID used to resolve the Property__c lookup before the reservation is stamped. */
        public String           pmsHotelId;
        /** Daily rate line items for the reservation; null-safe throughout the service. */
        public List<Reservation_Line_Item__c> reservationDailys;
    }
}
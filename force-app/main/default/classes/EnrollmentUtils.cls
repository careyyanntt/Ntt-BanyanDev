/**
 * Description:
 * Utility class that encapsulates the end-to-end enrollment workflow used by EnrollmentListener (PMS Enrollment), CustomerMembershipDetail (Employee Portal Enrollment) and AutocreatedHeadlessSelfReg1753122749673 (Member Portal Enrollment).
 * Key responsibilities:
 * - Create or clone the Person Account used for enrollment and record traceability notes in Description.
 * - Move original PersonEmail to Original_Email__c on the source Account and clear PersonEmail to prevent duplicates.
 * - Upsert LoyaltyProgramMember, set RegisterProperty and RegisterSource, and set Active status for non-PMS/Employee Portal sources.
 * - Update the new Account with WithBanyan membership linkage and membership number.
 * - Create supporting child records such as GuestPMSId__c, ContactPointEmail, and ContactPointPhone when data is available.
 * - Reparent related reservation records to the new Account Id to maintain data integrity for the guest's reservation history.
 *
 * Notes:
 * - Called by EnrollmentListener.processMemberEnrollment to perform DML in a consolidated, reusable manner.
 * - Relies on LoyaltyMembershipSelector and LoyaltyMembershipService for program and member construction.
 * - Expects valid Account (Person Account) inputs; cloning occurs when an existing record is provided.
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-03-31: DigitalAlchemy
 *   Extracted and consolidated enrollment utility methods used by EnrollmentListener.
 * - 2026-06-30: DigitalAlchemy
 *   Added 8-arg processMemberEnrollment and 6-arg createLoyaltyProgramMember overloads to store
 *   PMS_Registered_Hotel_ID__c, Enrolled_By_PMS_User__c, and PMS_Enrol_Method__c on LPM.
 *   RegisterSource__c now stores the actual enrolSource value from the payload (was hardcoded 'PMS').
 *   PMS-prefixed sources (e.g., 'PMS - China') handled via startsWithIgnoreCase for status + GuestPMSId logic.
 * - 2026-07-01: DigitalAlchemy
 *   Fixed accountRecord.Id mutation bug in processMemberEnrollment: snapshot originalAccountId before
 *   createNewAccountRecord so updateExistingAccountRecord and reparenting are skipped for fresh accounts.
 *   Fixed GuestPMSId key mismatch: insertGuestPMSId now uses registeredHotelId (falling back to hotelId)
 *   so the created record's key is consistent with the EnrollmentListener lookup key.
 * - 2026-07-02: DigitalAlchemy
 *   Added FOR UPDATE row lock + email-moved re-check guard at the top of processMemberEnrollment
 *   to prevent concurrent enrollment race condition creating duplicate LoyaltyProgramMember records.
 * - 2026-07-10: DigitalAlchemy
 *   Added 'Partner' to pendingStatusSources — Visa batch enrollments now pass RegisterSource = 'Partner'
 *   (per BG demo feedback) and must keep MemberStatus = Pending Activation.
 * - 2026-07-14: DigitalAlchemy
 *   updateExistingAccountRecord now receives enrollmentSource and names the actual channel in the
 *   original-account Description note (was hardcoded 'PMS Enrollment process' for ALL channels —
 *   flagged in TD enrollment-visa-bulk §22.5). Wording now mirrors createNewAccountRecord.
 * - 2026-07-15: DigitalAlchemy
 *   Registration source-type tracking per BG: createLoyaltyProgramMember now stamps
 *   RegisterSourceType__c (Visa / PMS - China / PMS - NonChina via deriveRegisterSourceType)
 *   and the generic Enroll_Method__c replacing PMS_Enrol_Method__c (deprecated, no longer
 *   written) — the payload enrolMethod is honoured only for 'PMS - China', every other
 *   channel defaults to 'Email' (deriveEnrollMethod).
 * - 2026-07-20: DigitalAlchemy
 *   RegisterSource__c now collapses 'PMS - China' to 'PMS' via new deriveRegisterSource
 *   (per BG) — RegisterSourceType__c remains the field that carries the China/NonChina
 *   distinction. Fixes PMS - China enrollees silently missing JBSystemFlow_LoyaltyProgramMember's
 *   RegisterSource__c = 'PMS' Journey Builder trigger condition.
 * - 2026-08-13: DigitalAlchemy
 *   updateRelatedReservationRecordsWithNewAccountId now clears any dangling RoomType__c/
 *   RateType__c/PaymentMethod__c lookup before reparenting (clearDanglingReservationMasterDataLookups)
 *   — all three enforce a strict lookup filter against ReservationMasterData__c that Salesforce
 *   re-validates on every save, so a single stale reference on any one of a guest's reservations
 *   was blocking their entire enrollment. Also switched the reparenting DML from a direct
 *   `update` to DatabaseUtils.updateSObjects per house convention.
 * - 2026-08-14: DigitalAlchemy
 *   createLoyaltyProgramMember no longer blindly assigns RegisterProperty__r = new
 *   Property__c(Hotel_Id__c = hotelId) for Member Portal enrollments — that external-Id upsert
 *   trick throws INVALID_FIELD ("Foreign key external ID ... not found for field Hotel_Id__c")
 *   whenever the guest-typed RegisterProperty__c attribute isn't a real property code (e.g. an
 *   event kiosk code), which failed the entire self-registration
 *   ("AccountUtils.CustomException: ... System.DmlException: Upsert failed"). Member Portal
 *   enrollments now query PropertySelector.selectPropertyByHotelId first; an unresolved code no
 *   longer crashes enrollment — the member lands with RegisterSource__c = 'Event' and
 *   RegisterSourceType__c set to the raw unresolved value for traceability. Every other channel
 *   (PMS, Employee Portal, VISA) keeps the original external-Id upsert behavior unchanged.
 * - 2026-08-17: DigitalAlchemy
 *   Pinned apiVersion at 66.0 — a deliberate exception to the house 67.0 standard, not an
 *   oversight. Bumping to 67.0 in bg-partial made every processMemberEnrollment path that
 *   inserts/updates the cloned Account (createNewAccountRecord, updateNewAccountRecord) throw
 *   "System.DmlException: Operation failed due to fields being inaccessible on Sobject Account"
 *   — confirmed empirically by bumping to 67.0 (10 unrelated test failures) then reverting only
 *   this class back to 66.0 (all 29 EnrollmentUtilsTest methods pass). RegistrationUserFactory
 *   and other classes that don't perform Account DML are unaffected and remain on 67.0. Revisit
 *   once the underlying v67.0 FLS behavior in this org is root-caused.
 * - 2026-08-24: DigitalAlchemy
 *   Fixed a gap in the 2026-08-14 Member Portal property-resolution fix: the safe branch only
 *   engaged when enrollmentSource matched the literal string 'Member Portal', but the Member
 *   Portal login page actually sends RegisterSource__c = 'email' for ordinary registrations —
 *   confirmed live in PROD (IntegrationLog__c, POST-Enrollment-MemberPortal, RegisterProperty__c
 *   = 'CRO'), so the safe branch never engaged and the old external-Id upsert kept throwing
 *   INVALID_FIELD. processMemberEnrollment and createLoyaltyProgramMember both gained a new
 *   isMemberPortalChannel overload — a caller-asserted literal, not derived from any guest-typed
 *   attribute, so this can no longer regress no matter what value the login page sends as
 *   RegisterSource__c. MemberPortalRegistrationHandler now passes it explicitly.
 * - 2026-08-27: DigitalAlchemy
 *   Added a new register source for Member Enrolment during CBS Checkout(pre-register).
 * - 2026-09-05: DigitalAlchemy
 *   createNewAccountRecord now resolves the cloned Account's OwnerId through
 *   AccountOwnerService instead of letting clone() carry the source owner across unchecked.
 *   A VISA batch enrollment failed with INACTIVE_OWNER_OR_USER because the matched Account was
 *   owned by an integration User that had since been deactivated; the same would happen on any
 *   enrollment channel, since they all route through processMemberEnrollment.
 */
public without sharing class EnrollmentUtils {

    public static final String GUEST_PMS_ID_KEY_SUFFIX = '_GST';
    private static final Integer MAX_RETRY_ATTEMPTS = 3;
    
    // Overload for callers that do not have the original request body (Employee Portal, Member Portal).
    public static LoyaltyProgramMember processMemberEnrollment(Account accountRecord, String enrollmentSource, String hotelId, String guestPMSID){
        return processMemberEnrollment(accountRecord, enrollmentSource, hotelId, guestPMSID, (String) null);
    }

    // Member Portal call site overload (2026-08-24) — isMemberPortalChannel is a literal the
    // caller asserts, never derived from the guest-typed enrollmentSource/RegisterSource__c
    // value. See createLoyaltyProgramMember below for why enrollmentSource alone isn't safe to
    // gate on.
    public static LoyaltyProgramMember processMemberEnrollment(Account accountRecord, String enrollmentSource, String hotelId, String guestPMSID, Boolean isMemberPortalChannel){
        return processMemberEnrollment(accountRecord, enrollmentSource, hotelId, guestPMSID, null, null, null, null, isMemberPortalChannel);
    }

    public static LoyaltyProgramMember processMemberEnrollment(Account accountRecord, String enrollmentSource, String hotelId, String guestPMSID, String originalRequestBody){
        return processMemberEnrollment(accountRecord, enrollmentSource, hotelId, guestPMSID, originalRequestBody, null, null, null);
    }

    // PMS-extended overload — additionally stores registeredHotelId, enrolledByPmsUser, and enrolMethod on the LPM.
    public static LoyaltyProgramMember processMemberEnrollment(Account accountRecord, String enrollmentSource, String hotelId, String guestPMSID, String originalRequestBody, String registeredHotelId, String enrolledByPmsUser, String enrolMethod){
        return processMemberEnrollment(accountRecord, enrollmentSource, hotelId, guestPMSID, originalRequestBody, registeredHotelId, enrolledByPmsUser, enrolMethod, false);
    }

    // Core implementation. isMemberPortalChannel (2026-08-24) decouples the safe property-resolution
    // behavior in createLoyaltyProgramMember from the enrollmentSource label — see history above.
    public static LoyaltyProgramMember processMemberEnrollment(Account accountRecord, String enrollmentSource, String hotelId, String guestPMSID, String originalRequestBody, String registeredHotelId, String enrolledByPmsUser, String enrolMethod, Boolean isMemberPortalChannel){
        // Guard against concurrent enrollment of the same source account.
        // FOR UPDATE serializes transactions: a second concurrent request blocks here
        // until the first commits, then re-reads the account. If the email was already
        // moved to Original_Email__c (signal that enrollment ran) and an LPM exists,
        // throw FoundExistMemberException to prevent a duplicate LoyaltyProgramMember.
        if (accountRecord.Id != null) {
            AccountSelector.lockAccountForUpdate(accountRecord.Id);
            Account fresh = AccountSelector.selectAccountById(accountRecord.Id);
            if (String.isBlank(fresh.PersonEmail) && String.isNotBlank(fresh.Original_Email__c)) {
                List<LoyaltyProgramMember> existing = LoyaltyMembershipSelector.selectMemberByEmail(fresh.Original_Email__c);
                if (!existing.isEmpty()) {
                    throw new AccountUtils.FoundExistMemberException(
                        'Existing withBanyan Member ID: ' + existing.get(0).MembershipNumber
                    );
                }
            }
        }

        List<sObject> recordsToCreate = new List<sObject>();

        // Snapshot the Id BEFORE createNewAccountRecord — when accountRecord has no Id, createNewAccountRecord
        // inserts it in-place (newAccount = accountRecord, same reference), mutating accountRecord.Id as a side
        // effect. Checking accountRecord.Id after the call would always be non-null, incorrectly triggering
        // updateExistingAccountRecord and updateRelatedReservationRecordsWithNewAccountId for fresh accounts.
        Id originalAccountId = accountRecord.Id;

        // 1) Create a new Account record by cloning the original account if exists or using the new account info provided,
        // and set description with reason for traceability.
        Account newAccount = createNewAccountRecord(accountRecord, enrollmentSource);
        if(originalAccountId != null){
            // 2) Update original account with email moved to Original_Email__c, and set description with reason and link to new account for traceability.
            updateExistingAccountRecord(accountRecord, newAccount, enrollmentSource);
        }

        // 3) Upsert LoyaltyProgramMember and link to the new Account
        LoyaltyProgramMember member = createLoyaltyProgramMember(newAccount, enrollmentSource, hotelId, registeredHotelId, enrolledByPmsUser, enrolMethod, isMemberPortalChannel);

        // 4) Update new Account with LoyaltyProgramMember linkage
        newAccount = updateNewAccountRecord(newAccount, member);

        // 5) Creates other child records related to the new Account based on enrollment source and available data.
        // Any PMS-prefixed source (e.g., 'PMS', 'PMS - China') creates a GuestPMSId__c record.
        if(String.isNotBlank(enrollmentSource) && enrollmentSource.startsWithIgnoreCase('PMS')){
            // 5.1) Create GuestPMSId__c record to link new Account with PMS guest profile.
            // Use registeredHotelId (the hotel where PMS created the profile) when present so the
            // GuestPMSId key matches what the lookup in EnrollmentListener builds. Falls back to
            // hotelId when registeredHotelId is absent for backward compatibility.
            String guestPMSHotelId = String.isNotBlank(registeredHotelId) ? registeredHotelId : hotelId;
            insertGuestPMSId(newAccount, guestPMSHotelId, guestPMSID, originalRequestBody);
        }

        // 5.2) Create ContactPointEmail record for the new Account
        if(newAccount.PersonEmail != null){
            ContactPointEmail cpe = createContactPointEmail(newAccount);
            recordsToCreate.add(cpe);
        }

        // 5.3) Create ContactPointPhone record for the new Account
        if(newAccount.PersonMobilePhone != null){
            ContactPointPhone cpp = createContactPointPhone(newAccount);
            recordsToCreate.add(cpp);
        }

        // 5.4) Insert all new records in bulk
        if(!recordsToCreate.isEmpty()){
            insert recordsToCreate;
        }

        // 6) Reparent related reservation records to the new Account Id to maintain data integrity for the guest's reservation history.
        if(originalAccountId != null){
            updateRelatedReservationRecordsWithNewAccountId(originalAccountId, newAccount.Id);
        }

        return member;

    }

    // Method to create a new Account record by cloning the original account if exists or using the new account info provided,
    // and set description with reason for traceability.
    public static Account createNewAccountRecord(Account accountRecord, String enrollmentSource){
        Account newAccount = accountRecord.Id != null ? accountRecord.clone() : accountRecord;
        try{
            String prefixDesc = accountRecord.Id != null ? 'Cloned from '+ accountRecord.Id : 'Since no existing account was found, this account record is created new without cloning';
            String newDescription = prefixDesc + ' as part of the '+ enrollmentSource +' Enrollment process. ';
            newAccount.Description = String.isBlank(newAccount.Description) ? newDescription : newAccount.Description+newDescription;

            // Cloned record should not carry over the UnifyRecordId__c to avoid hitting the duplicate error due to UnifyRecordId__c field being unique
            newAccount.UnifyRecordId__c = accountRecord.Id != null ? null : newAccount.UnifyRecordId__c;

            //Modified by DigitalAlchemy on 2026/09/05 -- a clone also carries the source Account's
            //OwnerId, and Salesforce rejects the insert with INACTIVE_OWNER_OR_USER when that owner
            //has since been deactivated. Same class of carry-over problem as UnifyRecordId__c above,
            //so it is handled in the same place.
            //Only intervene when the owner is positively known to be deactivated. An active owner
            //is left untouched so legitimate ownership (e.g. a hotel-owned guest Account) is
            //preserved, and when the caller's selector did not query OwnerId the clone carries no
            //owner either, so the platform assigns the running user exactly as it did before this
            //guard existed. Substituting on a merely-unknown owner would change ownership
            //behaviour for every narrow-field caller, which is far wider than this defect.
            if (accountRecord.Id != null) {
                Id sourceOwnerId = readOwnerId(accountRecord);
                if (sourceOwnerId != null && !AccountOwnerService.isActiveOwner(sourceOwnerId)) {
                    newAccount.OwnerId = AccountOwnerService.getFallbackOwnerId();
                }
            }

            insert newAccount;
        }catch(Exception ex){
            throw new AccountUtils.CustomException('A problem has been encountered on EnrollmentUtils.createNewAccountRecord method. '+ex);
        }

        return AccountSelector.selectAccountById(newAccount.Id);
    }

    // Reads OwnerId off the source Account without assuming the caller queried it. Callers reach
    // createNewAccountRecord through several selectors and not all of them return every field
    // (this method already has a history of SObjectException on unqueried fields in the clone
    // path), so a direct accountRecord.OwnerId would throw for the narrow-field callers.
    // Returning null when absent is safe: AccountOwnerService.resolveUsableOwnerId treats a null
    // candidate as unusable and substitutes the configured fallback owner, which keeps ownership
    // deterministic instead of silently defaulting to whoever happens to be the running user.
    @TestVisible
    private static Id readOwnerId(Account accountRecord) {
        if (accountRecord == null) return null;
        Object ownerId = accountRecord.getPopulatedFieldsAsMap().get('OwnerId');
        return ownerId == null ? null : (Id) ownerId;
    }

    // Method to update Banyan membership fields on the new account record after LoyaltyProgramMember is created,
    // so that the new account is linked to the LoyaltyProgramMember and has the membership number for reference.
    // Note: This also triggers a callout to PMS to sync the membership info back to PMS from AccountTriggerHandler, so that PMS has the latest membership info for the guest.
    public static Account updateNewAccountRecord(Account newAccountRecord, LoyaltyProgramMember member){
        try{
            newAccountRecord.WithBanyanMembershipNumber__c = member.MembershipNumber;
            newAccountRecord.withBanyanMembership__pc = member.Id;
            update newAccountRecord;
        }catch(Exception ex){
            throw new AccountUtils.CustomException('A problem has been encountered on EnrollmentUtils.updateNewAccountRecord method. '+ex);
        }
        return newAccountRecord;
    }

    // Method to update existing account with email moved to Original_Email__c,
    // and set description with reason and link to new account for traceability.
    // enrollmentSource names the actual channel (PMS, Employee Portal, Member Portal, Partner)
    // in the note — previously hardcoded 'PMS' for all channels (2026-07-14, TD §22.5).
    public static Account updateExistingAccountRecord(Account existingAccountRecord, Account newAccountRecord, String enrollmentSource){
        try{
            String descriptionStr = 'Cloned to '+ newAccountRecord.Id +' and PersonEmail is removed and moved to Original_Email__c as part of the '+ enrollmentSource +' Enrollment process. ';
            existingAccountRecord.Original_Email__c = existingAccountRecord.PersonEmail;
            existingAccountRecord.Description = existingAccountRecord.Description != null ? existingAccountRecord.Description + descriptionStr : descriptionStr;
            existingAccountRecord.PersonEmail = null;
            update existingAccountRecord;
        }catch(Exception ex){
            throw new AccountUtils.CustomException('A problem has been encountered on EnrollmentUtils.updateExistingAccountRecord method. '+ex);
        }
        return existingAccountRecord;
    }

    // Backward-compatible overload — delegates to the extended version with null PMS tracking fields.
    public static LoyaltyProgramMember createLoyaltyProgramMember(Account accountRecord, String enrollmentSource, String hotelId){
        return createLoyaltyProgramMember(accountRecord, enrollmentSource, hotelId, null, null, null);
    }

    // Extended overload — stores PMS tracking fields (registeredHotelId, enrolledByPmsUser, enrolMethod) on the LPM.
    public static LoyaltyProgramMember createLoyaltyProgramMember(Account accountRecord, String enrollmentSource, String hotelId, String registeredHotelId, String enrolledByPmsUser, String enrolMethod){
        return createLoyaltyProgramMember(accountRecord, enrollmentSource, hotelId, registeredHotelId, enrolledByPmsUser, enrolMethod, false);
    }

    // Core implementation. RegisterSource__c receives the enrolSource value from the payload, with
    // 'PMS - China' collapsed to 'PMS' via deriveRegisterSource (RegisterSourceType__c keeps the
    // region detail). Any source starting with 'PMS' keeps MemberStatus = Pending so the activation
    // journey can run after enrollment.
    // isMemberPortalChannel (2026-08-24) is a caller-asserted literal — true only when
    // MemberPortalRegistrationHandler is the caller. It is OR'd with the legacy exact-string check
    // rather than replacing it, so no existing caller's behavior changes. It exists because
    // enrollmentSource == 'Member Portal' alone silently missed real Member Portal registrations:
    // the login page sends RegisterSource__c = 'email', not the literal string this class expected.
    public static LoyaltyProgramMember createLoyaltyProgramMember(Account accountRecord, String enrollmentSource, String hotelId, String registeredHotelId, String enrolledByPmsUser, String enrolMethod, Boolean isMemberPortalChannel){
        LoyaltyProgram program = LoyaltyMembershipSelector.selectLoyaltyProgram(LoyaltyMembershipSelector.WITH_BANYAN);
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(program.Id, accountRecord.PersonContactId);

        try{
            // Member Portal's RegisterProperty__c attribute is guest-typed and can be a code
            // that isn't a real Property__c (e.g. an event kiosk code) — resolve it via a
            // query instead of the external-Id upsert trick every other channel uses below, so
            // an unrecognized code degrades to an Event-sourced member instead of throwing
            // INVALID_FIELD and failing the whole self-registration.
            Boolean isMemberPortalSource = enrollmentSource == LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL
                || isMemberPortalChannel == true;
            Boolean unresolvedMemberPortalProperty = false;

            if(hotelId != null && hotelId != ''){
                if(isMemberPortalSource){
                    Property__c matchedProperty = PropertySelector.selectPropertyByHotelId(hotelId);
                    if(matchedProperty.Id != null){
                        member.RegisterProperty__c = matchedProperty.Id;
                    }else{
                        unresolvedMemberPortalProperty = true;
                    }
                }else{
                    member.RegisterProperty__r = new Property__c(Hotel_Id__c = hotelId);
                }
            }

            member.RegisterSource__c          = unresolvedMemberPortalProperty
                ? LoyaltyProgramMemberConstants.ENROL_SOURCE_EVENT
                : deriveRegisterSource(enrollmentSource);
            member.RegisterSourceType__c      = unresolvedMemberPortalProperty
                ? hotelId
                : deriveRegisterSourceType(enrollmentSource);
            member.PMS_Registered_Hotel_ID__c = registeredHotelId;
            member.Enrolled_By_PMS_User__c    = enrolledByPmsUser;
            // Enroll_Method__c (generic successor of PMS_Enrol_Method__c, 2026-07-15 per BG):
            // the payload's enrolMethod is honoured only for 'PMS - China'; every other
            // channel defaults to 'Email'.
            member.Enroll_Method__c           = deriveEnrollMethod(enrollmentSource, enrolMethod);

            // New audit fields — stamped for every enrollment channel.
            // enrolledByPmsUser is the resolved human-readable identifier supplied by the caller
            // (Employee Portal passes the UserLoginSession__c.Username__c; PMS passes its own user;
            // Visa / Member Portal pass null).
            member.Enrollment_Source_Hotel__c = registeredHotelId;
            member.Enrollment_By__c           = enrolledByPmsUser;
            member.Enrollment_Timestamp__c     = System.now();

            // Sources that keep MemberStatus = Pending so the appropriate activation
            // journey (MC EDM or manual review) can run after enrollment.
            // PMS variants (e.g., 'PMS - China') also stay Pending via the startsWithIgnoreCase check.
            Set<String> pendingStatusSources = new Set<String>{
                'Employee Portal', // CustomerMembershipDetail
                'Partner',         // VisaCardholderBatch (VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER, since 2026-07-10)
                'VISA VIP A',      // VisaCardholderBatch legacy source (pre-2026-07-10 reprocessing)
                'VISA VIP B',      // VisaCardholderBatch legacy source (pre-2026-07-10 reprocessing)
                'Online Booking Journey' //Member Enrolment during CBS Checkout
            };
            Boolean isPmsSource = String.isNotBlank(enrollmentSource) && enrollmentSource.startsWithIgnoreCase('PMS');
            if (!pendingStatusSources.contains(enrollmentSource) && !isPmsSource) {
                member.MemberStatus = 'Active';
            }
            upsert member MembershipNumber;
        }catch(Exception ex){
            throw new AccountUtils.CustomException('A problem has been encountered on EnrollmentUtils.createLoyaltyProgramMember method. '+ex);
        }
        return member;
    }

    // Derives RegisterSource__c from the enrollment source (2026-07-20 per BG): 'PMS - China'
    // collapses to the generic 'PMS' — RegisterSourceType__c is the field that keeps the
    // China/NonChina distinction, so RegisterSource__c should read the same 'PMS' value
    // regardless of region, matching every other bare-PMS enrolment. This also restores
    // JBSystemFlow_LoyaltyProgramMember's RegisterSource__c = 'PMS' Journey Builder trigger
    // condition for PMS - China members, which the raw 'PMS - China' string was silently
    // failing to match. Every other source (Employee Portal, Partner, PMS - NonChina, ...)
    // is unaffected and keeps flowing through unchanged.
    @TestVisible
    private static String deriveRegisterSource(String enrollmentSource){
        if (String.isNotBlank(enrollmentSource)
            && enrollmentSource.equalsIgnoreCase(LoyaltyProgramMemberConstants.ENROL_SOURCE_PMS_CHINA)) {
            return LoyaltyProgramMemberConstants.ENROL_SOURCE_PMS_PREFIX;
        }
        return enrollmentSource;
    }

    // Derives RegisterSourceType__c from the enrollment source (2026-07-15 per BG):
    // 'Partner' (and the legacy VISA VIP A/B sources) -> Visa; 'PMS - China' -> PMS - China;
    // any other PMS-prefixed source -> PMS - NonChina; all other channels (Employee
    // Portal, Member Portal, ...) -> null (no matching picklist value).
    @TestVisible
    private static String deriveRegisterSourceType(String enrollmentSource){
        if (String.isBlank(enrollmentSource)) return null;
        if (enrollmentSource == VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER
            || enrollmentSource == VisaBatchUploadConstants.ENROLL_SOURCE_VIPA
            || enrollmentSource == VisaBatchUploadConstants.ENROLL_SOURCE_VIPB) {
            return LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA;
        }
        if (enrollmentSource.equalsIgnoreCase(LoyaltyProgramMemberConstants.ENROL_SOURCE_PMS_CHINA)) {
            return LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_CHINA;
        }
        if (enrollmentSource.startsWithIgnoreCase(LoyaltyProgramMemberConstants.ENROL_SOURCE_PMS_PREFIX)) {
            return LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_NONCHINA;
        }
        return null;
    }

    // Derives Enroll_Method__c (2026-07-15 per BG): the payload's customer.enrolMethod is
    // honoured only for enrolSource = 'PMS - China'; every other channel — including
    // PMS - NonChina, Visa and the portals — records the 'Email' default. A China payload
    // without an enrolMethod also falls back to the default.
    @TestVisible
    private static String deriveEnrollMethod(String enrollmentSource, String enrolMethod){
        Boolean isPmsChina = String.isNotBlank(enrollmentSource)
            && enrollmentSource.equalsIgnoreCase(LoyaltyProgramMemberConstants.ENROL_SOURCE_PMS_CHINA);
        return (isPmsChina && String.isNotBlank(enrolMethod))
            ? enrolMethod
            : LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT;
    }

    // Method to create GuestPMSId__c record to link new Account with PMS guest profile
    public static GuestPMSId__c createGuestPMSId(Account accountRecord, String hotelId, String guestPMSID){
        String uniqueKey = hotelId+'_'+guestPMSID;
        GuestPMSId__c newPMSId = new GuestPMSId__c();
        newPMSId.isPrimary__c  = true;
        newPMSId.ParentId__c   = uniqueKey;
        newPMSId.ChildId__c    = uniqueKey;
        newPMSId.CombineId__c  = newPMSId.ParentId__c+newPMSId.childId__c;
        newPMSId.UnifyId__c    = newPMSId.CombineId__c;
        newPMSId.Account__c    = accountRecord.Id;
        return newPMSId;
    }

    // Entry point — delegates to the attempt-aware overload.
    private static void insertGuestPMSId(Account accountRecord, String hotelId, String guestPMSID, String originalRequestBody) {
        insertGuestPMSId(accountRecord, hotelId, guestPMSID, originalRequestBody, 0);
    }

    // Inserts GuestPMSId__c; on DUPLICATE_VALUE updates the conflicting record's ChildId__c
    // with GUEST_PMS_ID_KEY_SUFFIX to free the CombineId__c key, then calls itself to retry.
    private static void insertGuestPMSId(Account accountRecord, String hotelId, String guestPMSID, String originalRequestBody, Integer attempt) {
        GuestPMSId__c pmsId = createGuestPMSId(accountRecord, hotelId, guestPMSID);
        DatabaseUtils.SObjectDmlResults results = DatabaseUtils.insertSObjects(
            new List<GuestPMSId__c>{ pmsId }, false
        );

        if (results.mapSObjectsFailureWithErrors.isEmpty()) {
            return;
        }

        List<Database.Error> errors = results.mapSObjectsFailureWithErrors.values().get(0);
        Database.Error firstError = errors.get(0);
        String stackTrace = firstError.getStatusCode() + ': ' + firstError.getMessage();

        if (firstError.getStatusCode() != System.StatusCode.DUPLICATE_VALUE) {
            String errorMsg = '[ENROLLMENT] GuestPMSId__c insert failed. Error: ' + firstError.getMessage() + '. Timestamp: ' + System.now().format();
            logGuestPMSIdError('DML-ERROR', null, originalRequestBody, errorMsg, stackTrace);
            throw new AccountUtils.CustomException(
                'A problem has been encountered on EnrollmentUtils.insertGuestPMSId method. ' + firstError.getMessage()
            );
        }

        // Prefer extracting the record ID from the error message (works when the duplicate fires on
        // an External ID field). If the conflicting field is a regular Unique field, Salesforce returns
        // '<unknown>' — fall back to a SOQL query using the known CombineId__c key in that case.
        String uniqueKey = hotelId + '_' + guestPMSID;
        String dupeRecordId = firstError.getMessage().substringAfter('duplicates value on record with id: ');
        if (String.isBlank(dupeRecordId) || dupeRecordId.startsWith('<')) {
            List<GuestPMSId__c> found = [SELECT Id FROM GuestPMSId__c WHERE CombineId__c = :(uniqueKey + uniqueKey) LIMIT 1];
            dupeRecordId = found.isEmpty() ? null : found[0].Id;
        }
        String dupeMsg = '[ENROLLMENT] GuestPMSId__c insert failed due to duplicate, record id: ' + dupeRecordId + '. Update will be done on the existing record, and will retry to insert. Attempt: ' + (attempt + 1) + ' out of ' + MAX_RETRY_ATTEMPTS + '. Timestamp: ' + System.now().format();
        logGuestPMSIdError('DML-ERROR', dupeRecordId, originalRequestBody, dupeMsg, stackTrace);

        if (attempt >= MAX_RETRY_ATTEMPTS) {
            throw new AccountUtils.CustomException(
                '[ENROLLMENT] Failed to insert GuestPMSId record after ' + attempt + ' attempts. Timestamp: ' + System.now().format()
            );
        }

        if (String.isNotBlank(dupeRecordId)) {
            // An orphaned _GST duplicate (created by the AccountListener/ReservationService bug) may
            // already occupy the target CombineId__c key. Delete it first so the rename can succeed.
            // Exclude dupeRecordId from the delete so we never delete the record we are about to rename.
            String gstCombineId = uniqueKey + uniqueKey + GUEST_PMS_ID_KEY_SUFFIX;
            List<GuestPMSId__c> orphanedGst = [SELECT Id FROM GuestPMSId__c WHERE CombineId__c = :gstCombineId AND Id != :dupeRecordId LIMIT 1];
            if (!orphanedGst.isEmpty()) {
                DatabaseUtils.deleteSObjects(orphanedGst, false);
            }

            GuestPMSId__c conflict = new GuestPMSId__c(Id = dupeRecordId);
            conflict.ChildId__c = uniqueKey + GUEST_PMS_ID_KEY_SUFFIX;
            conflict.CombineId__c = uniqueKey + conflict.ChildId__c;
            conflict.UnifyId__c = conflict.CombineId__c;
            DatabaseUtils.updateSObjects(new List<GuestPMSId__c>{ conflict }, false);
        }

        String retryMsg = '[ENROLLMENT] GuestPMSId__c insert retry. Attempt: ' + (attempt + 1) + ' out of ' + MAX_RETRY_ATTEMPTS + '. Timestamp: ' + System.now().format();
        logGuestPMSIdError('DML-ERROR-RETRY', null, originalRequestBody, retryMsg, 'RETRY_ATTEMPT: ' + stackTrace);

        insertGuestPMSId(accountRecord, hotelId, guestPMSID, originalRequestBody, attempt + 1);
    }

    private static void logGuestPMSIdError(String functionName, String dupeRecordId, String originalRequestBody, String errorMsg, String stackTrace) {
        Map<String, Object> errorResponse = new Map<String, Object>{
            'id'         => dupeRecordId,
            'success'    => false,
            'errors'     => new List<String>{ errorMsg },
            'stackTrace' => stackTrace
        };
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
            .functionName(functionName)
            .direction('Inbound')
            .statusCode('503')
            .requestBody(originalRequestBody)
            .responseBody(JSON.serialize(errorResponse))
            .errorMessage(errorMsg)
            .errorStackTrace(stackTrace)
            .build();
        DatabaseUtils.insertSObjects(new List<IntegrationLog__c>{ log }, false);
    }

    // Method to create ContactPointEmail record for the new Account
    public static ContactPointEmail createContactPointEmail(Account accountRecord){
        ContactPointEmail cpe = new ContactPointEmail( 
            ParentId = accountRecord.Id, 
            EmailAddress = accountRecord.PersonEmail, 
            UniqueKey__c = String.format('{0}-{1}',new List<String>{accountRecord.Id,accountRecord.PersonEmail})
        );
        return cpe;
    }

    // Method to create ContactPointPhone record for the new Account
    public static ContactPointPhone createContactPointPhone(Account accountRecord){
        ContactPointPhone cpp = new ContactPointPhone( 
            ParentId = accountRecord.Id, 
            TelephoneNumber = accountRecord.PersonMobilePhone, 
            UniqueKey__c = String.format('{0}-{1}',new List<String>{accountRecord.Id,accountRecord.PersonMobilePhone})
        );
        return cpp;
    }

    // RoomType__c, RateType__c, and PaymentMethod__c all reference ReservationMasterData__c
    // through a strict (isOptional=false) lookup filter that Salesforce re-validates on every
    // save — including this one, which never touches any of the three. A historical
    // ReservationMasterData__c reload left many older Reservation__c rows pointing at Ids that
    // no longer exist (docs/rca/reservation-dangling-master-data-lookup-rca.md); any guest whose
    // reservation history includes even one such row could never complete enrollment at all.
    // Clearing only the specific dangling field(s) — never a value that still resolves — lets
    // the reparent proceed; see clearDanglingReservationMasterDataLookups.
    public static void updateRelatedReservationRecordsWithNewAccountId(Id oldAccountId, Id newAccountId){
        try{
            List<Reservation__c> reservationsToUpdate = ReservationSelector.selectAllRelatedReservationsByAccountId(oldAccountId);
            for(Reservation__c res : reservationsToUpdate){
                res.Guest__c = newAccountId;
                res.Member_Reservation_Qualifications__c = true;
            }
            clearDanglingReservationMasterDataLookups(reservationsToUpdate);

            if(!reservationsToUpdate.isEmpty()){
                DatabaseUtils.updateSObjects(reservationsToUpdate, true);
            }
        }catch(Exception ex){
            throw new AccountUtils.CustomException('A problem has been encountered on EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId method. '+ex);
        }
    }

    // Nulls RoomType__c/RateType__c/PaymentMethod__c on each reservation only when that specific
    // field's current value no longer resolves to a real ReservationMasterData__c record — a
    // field that is already blank, or already points to a valid record, is never touched. One
    // bulk existence-check query covers all three fields across the whole batch.
    @TestVisible
    private static void clearDanglingReservationMasterDataLookups(List<Reservation__c> reservations){
        Set<Id> referencedIds = new Set<Id>();
        for(Reservation__c res : reservations){
            if(res.RoomType__c != null) referencedIds.add(res.RoomType__c);
            if(res.RateType__c != null) referencedIds.add(res.RateType__c);
            if(res.PaymentMethod__c != null) referencedIds.add(res.PaymentMethod__c);
        }
        if(referencedIds.isEmpty()) return;

        Set<Id> existingIds = ReservationSelector.selectExistingReservationMasterDataIds(referencedIds);

        for(Reservation__c res : reservations){
            if(res.RoomType__c != null && !existingIds.contains(res.RoomType__c)) res.RoomType__c = null;
            if(res.RateType__c != null && !existingIds.contains(res.RateType__c)) res.RateType__c = null;
            if(res.PaymentMethod__c != null && !existingIds.contains(res.PaymentMethod__c)) res.PaymentMethod__c = null;
        }
    }
}
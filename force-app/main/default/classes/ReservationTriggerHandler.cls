/**
 * Trigger handler for Reservation__c.
 * Owns reservation status normalisation, post-stay survey URL stamping and the
 * creation of Loyalty Cloud TransactionJournal records for qualifying member stays.
 *
 * This service can be called by:
 * - ReservationTrigger
 *
 * Key Features:
 * - Status reconciliation for API-driven updates
 * - Post-stay survey URL generation on check-out
 * - TransactionJournal creation at check-in / check-out, with mid-stay enrolment catch-up
 *
 * @group Reservation
 * @see TransactionJournalSelector
 * @see TransactionJournalConstants
 *
 * History:
 * 2026-09-11: DigitalAlchemy
 * Added history block. Reworked doCreateTransactionJournal for BG's mid-stay enrolment
 * scenario: a guest who checks in as a non-member and enrols before check-out now gets
 * the missing Checked In journal (backdated to arrival) created alongside the Checked Out
 * one. Added a per-reservation duplicate guard (no second journal of the same sub type),
 * a reference-data guard (skip and log instead of silently inserting null lookups), moved
 * the insert to DatabaseUtils, and removed the Test.isRunningTest() bypass so tests can
 * assert real journals.
 *
 */
public class ReservationTriggerHandler extends TriggerHandler {
    public static final String SURVEY_PRO_API = 'SurveyProPostStay';
    public static final String CHECKED_IN  = 'Checked In';
    public static final String CHECKED_OUT = 'Checked Out';

    public List<Reservation__c> newRecords;
    public List<Reservation__c> oldRecords;
    public Map<Id,Reservation__c> oldMap;


    public ReservationTriggerHandler(){}

    public ReservationTriggerHandler newRecords(List<Reservation__c> new_records){
        this.newRecords = new_records;
        return this;
    }
    public ReservationTriggerHandler oldRecords(List<Reservation__c> old_records){
        this.oldRecords = old_records;
        return this;
    }
    public ReservationTriggerHandler oldMap(Map<Id,Reservation__c> old_map){
        this.oldMap = old_map;
        return this;
    }

    public override void beforeInsert(){
        if(TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus) this.doCalculateReservationStatus();
    }
    public override void beforeUpdate(){
        this.doCalculateReservationStatus();
        if(TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL)  this.doStampPostSurveyURL();
    }
    public override void afterInsert(){
        if(TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal) this.doCreateTransactionJournal();
    }
    public override void afterUpdate(){
        if(TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal) this.doCreateTransactionJournal();
    }

    private void doCalculateReservationStatus(){
        Set<String> checkingFields = new Set<String>{'Adult_Count__c',
                                                    'Arrival_Date__c',
                                                    'BookingEngineConfirmNo__c',
                                                    'Child_Count__c',
                                                    'Comments__c',
                                                    'Confirmation_Id__c',
                                                    'Departure_Date__c',
                                                    'Number_of_Rooms__c',
                                                    'Reservation_Id_PMS__c',
                                                    'Rate_Plan_Code__c',
                                                    'Payment_Method__c',
                                                    'Room_Type__c',
                                                    'Source_Code__c',
                                                    'Hotel_Name__c',
                                                    'PMSHotelId__c'};
        List<Reservation__c> reservationToEnqueue = new List<Reservation__c>();
        // for(Reservation__c eachReservation :this.newRecords){
        //     Reservation__c oldRecord = this.oldMap!=null?this.oldMap.get(eachReservation.Id):new Reservation__c();
        //     Boolean isFromCheckedIn = oldRecord.Id != null? oldRecord.Reservation_Status__c == 'Checked In':false; 
        //     Boolean isChangeStatus = oldRecord.Id != null? oldRecord.Reservation_Status__c != eachReservation.Reservation_Status__c : true; 
        //     Boolean isStatusUpdate = eachReservation.Reservation_Status__c == 'Modified';
        //     Boolean isStatusConfirm = eachReservation.Reservation_Status__c == 'Confirmed';
        //     if(isChangeStatus && isFromCheckedIn && (isStatusUpdate || isStatusConfirm)){
        //         eachReservation.Reservation_Status__c = 'Reverse Checked In';
        //     }

        // }

        for(Reservation__c eachReservation :this.newRecords){
            Reservation__c oldRecord = this.oldMap!=null?this.oldMap.get(eachReservation.Id):new Reservation__c();
            Boolean isStatusUpdate = eachReservation.Reservation_Status__c == 'Modified';
            Boolean isChangeByAPI = eachReservation.isChangeByAPI__c;
            Boolean isValueChange = false; 
            for(String eachField :checkingFields){
                isValueChange = isValueChange || (eachReservation.get(eachField) != oldRecord.get(eachField) );
            }
            if( isChangeByAPI && isStatusUpdate && !isValueChange ){
                eachReservation.Reservation_Status__c = oldRecord.Reservation_Status__c!=null?oldRecord.Reservation_Status__c:eachReservation.Reservation_Status__c;
            }else if(isChangeByAPI && isStatusUpdate && isValueChange){
                eachReservation.Reservation_Status__c = 'Modified Sent Email';
                if(eachReservation.Id != null ) reservationToEnqueue.add(new Reservation__c(Id=eachReservation.Id, Reservation_Status__c = 'Modified') );
            }

            eachReservation.isChangeByAPI__c = false;
        }
        if(!Test.isRunningTest() && !reservationToEnqueue.isEmpty()) System.enqueueJob(new ReservationUpdateStatusBackQueueable(reservationToEnqueue));
    }
    private void doStampPostSurveyURL(){
        Map<String, APICredential__mdt> apiCredentials = CustomMetdataSelector.selectMapAPIcredentialByNames(new Set<String>{SURVEY_PRO_API});
        Set<Id> propertyId = new Set<Id>();
        for(Reservation__c eachReservation:this.newRecords){
            propertyId.add(eachReservation.Property__c);
        }
        Map<Id, Property__c> hotelById = PropertySelector.selectMapPropertyByHotelSFIds(propertyId);

        for(Reservation__c eachReservation:this.newRecords){
            Reservation__c oldRecord = this.oldMap.get(eachReservation.Id);
            Boolean isChangeStatus = oldRecord.Reservation_Status__c != eachReservation.Reservation_Status__c; 
            Boolean isCheckOut = eachReservation.Reservation_Status__c == CHECKED_OUT;
            APICredential__mdt credential = apiCredentials.get(SURVEY_PRO_API);
            if( !(isChangeStatus && isCheckOut) ) continue;
            Property__c thisProperty = hotelById.get(eachReservation.Property__c);
            if(thisProperty == null || thisProperty.PostStaySurveyId__c == null || thisProperty.Hotel_Id__c == null ) continue;
            String concatenateString = String.format('{0}{1}{2}{3}{4}{5}{6}{7}{8}{9}{10}{11}{12}', new List<String>{
                credential.APIKey__c,
                DateUtil.toDateFormat(eachReservation.Arrival_Date__c),
                DateUtil.toDateFormat(eachReservation.Departure_Date__c),
                eachReservation.Confirmation_Id__c,
                eachReservation.Country_Code__c,
                eachReservation.Email__c!=null?eachReservation.Email__c:'',
                // eachReservation.Phone_Number_Formatted__c!=null?eachReservation.Phone_Number_Formatted__c:'',
                
                eachReservation.Guest_First_Name__c!=null?eachReservation.Guest_First_Name__c:'',
                eachReservation.Guest_Last_Name__c!=null?eachReservation.Guest_Last_Name__c:'' , 
                thisProperty.Hotel_Id__c, 
                eachReservation.Room_Id__c, 
                eachReservation.Room_Type__c,
                // eachReservation.Rate_Plan_Code__c,
                // eachReservation.Source_Code__c,
                // eachReservation.NoOfNights__c!=null?String.ValueOf(eachReservation.NoOfNights__c):'',
                thisProperty.PostStaySurveyId__c,
                eachReservation.Guest_Title__c!=null?eachReservation.Guest_Title__c:''
            });
            Blob key = Blob.valueOf(credential.APISecret__c);
            Blob data = Blob.valueOf(concatenateString);
            Blob hash = Crypto.generateMac('HmacSHA256', data, key);
            String signature = EncodingUtil.convertToHex(hash);
            // String endURL = String.format('{0}?apiKey={1}&checkin={2}&checkout={3}&email={4}&firstName={5}&lastName={6}&pmsId={7}&room={8}&roomType={9}&reservationSource={10}&surveyId={11}&sig={12}', 
            // String endURL = String.format('{0}?apiKey={1}&checkin={2}&checkout={3}&confirmationId={4}&country={5}&email={6}&firstName={7}&lastName={8}&pmsId={9}&room={10}&roomType={11}}&surveyId={12}&sig={13}', 
            String endURL = String.format('{0}?apiKey={1}&checkin={2}&checkout={3}&confirmationId={4}&country={5}&email={6}&firstName={7}&lastName={8}&pmsId={9}&room={10}&roomType={11}&surveyId={12}&title={13}&sig={14}', 

            // String endURL = String.format('{0}?apiKey={1}&checkin={2}&checkout={3}&email={4}&phoneNumber={5}&title={6}&firstName={7}&lastName={8}&pmsId={9}&room={10}&roomType={11}&rateCode={12}&sourceCode={13}&stayLength={14}&confirmationCode={15}&surveyId={16}&sig={17}', 
                new List<String>{   
                    credential.DomainURL__c, 
                    credential.APIKey__c,
                    DateUtil.toDateFormat(eachReservation.Arrival_Date__c),
                    DateUtil.toDateFormat(eachReservation.Departure_Date__c),
                    eachReservation.Confirmation_Id__c,
                    eachReservation.Country_Code__c,
                    eachReservation.Email__c!=null?eachReservation.Email__c:'',
                    eachReservation.Guest_First_Name__c!=null?eachReservation.Guest_First_Name__c:'',
                    eachReservation.Guest_Last_Name__c!=null?eachReservation.Guest_Last_Name__c:'' , 
                    thisProperty.Hotel_Id__c, 
                    eachReservation.Room_Id__c, 
                    eachReservation.Room_Type__c,
                    thisProperty.PostStaySurveyId__c,
                    eachReservation.Guest_Title__c!=null?eachReservation.Guest_Title__c:'',
                    signature
                });
            eachReservation.PostStaySurveyURL__c = endURL;

        }
    }
    // Creates Loyalty Cloud TransactionJournal records for qualifying member stays at check-in and
    // check-out. At check-out, a missing Checked In journal (guest enrolled mid-stay) is created
    // backdated to the arrival date. Never creates a second journal of the same sub type for one
    // reservation, and skips with an error log when the Loyalty reference records are missing.
    private void doCreateTransactionJournal(){
        // filter is change status to 'Checked In' or 'Checked Out'
        List<Reservation__c> candidates = new List<Reservation__c>();
        Set<Id> accountIds = new Set<Id>();
        Set<Id> reservationIds = new Set<Id>();
        for(Reservation__c newRecord : this.newRecords){
            Reservation__c oldRecord = this.oldMap != null ? this.oldMap.get(newRecord.Id) : null;
            Boolean isChangeStatus = oldRecord == null || oldRecord.Reservation_Status__c != newRecord.Reservation_Status__c;
            Boolean isStayEvent    = newRecord.Reservation_Status__c == CHECKED_IN || newRecord.Reservation_Status__c == CHECKED_OUT;
            if(isChangeStatus && isStayEvent && newRecord.IsQualifiedStay__c && newRecord.Guest__c != null){
                candidates.add(newRecord);
                accountIds.add(newRecord.Guest__c);
                reservationIds.add(newRecord.Id);
            }
        }
        if(candidates.isEmpty()) return;

        // find LoyaltyProgramMember
        Map<Id, LoyaltyProgramMember> memberByAccountId = new Map<Id, LoyaltyProgramMember>();
        for(LoyaltyProgramMember eachMember : LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(accountIds)){
            memberByAccountId.put(eachMember.Contact.AccountId, eachMember);
        }
        if(memberByAccountId.isEmpty()) return;

        // find loyalty program, journal type and journal sub types; all must exist or nothing is created
        LoyaltyProgram program = LoyaltyMembershipSelector.selectLoyaltyProgram(LoyaltyMembershipSelector.WITH_BANYAN);
        JournalType accrualType = null;
        for(JournalType eachType : LoyaltyMembershipSelector.selectJournalType(new Set<String>{TransactionJournalConstants.JOURNAL_TYPE_ACCRUAL})){
            if(eachType.Name == TransactionJournalConstants.JOURNAL_TYPE_ACCRUAL) accrualType = eachType;
        }
        JournalSubType checkedInSubType = null;
        JournalSubType checkedOutSubType = null;
        for(JournalSubType eachSubType : LoyaltyMembershipSelector.selectJournalSubType(new Set<String>{TransactionJournalConstants.SUBTYPE_CHECKED_IN, TransactionJournalConstants.SUBTYPE_CHECKED_OUT})){
            if(eachSubType.Name == TransactionJournalConstants.SUBTYPE_CHECKED_IN)  checkedInSubType  = eachSubType;
            if(eachSubType.Name == TransactionJournalConstants.SUBTYPE_CHECKED_OUT) checkedOutSubType = eachSubType;
        }
        if(program.Id == null || accrualType == null || checkedInSubType == null || checkedOutSubType == null){
            System.debug(LoggingLevel.ERROR, '[ReservationTriggerHandler] TransactionJournal creation skipped for '
                + candidates.size() + ' reservation(s): missing Loyalty reference data (program=' + (program.Id != null)
                + ', Accrual JournalType=' + (accrualType != null)
                + ', Checked In JournalSubType=' + (checkedInSubType != null)
                + ', Checked Out JournalSubType=' + (checkedOutSubType != null) + ').');
            return;
        }

        // sub types already journaled per reservation (duplicate guard)
        Map<Id, Set<String>> journaledSubTypesByReservation = new Map<Id, Set<String>>();
        for(TransactionJournal existing : TransactionJournalSelector.selectByReservationIds(reservationIds)){
            if(existing.JournalSubTypeId == null || existing.JournalSubType == null) continue;
            if(!journaledSubTypesByReservation.containsKey(existing.Reservation__c)){
                journaledSubTypesByReservation.put(existing.Reservation__c, new Set<String>());
            }
            journaledSubTypesByReservation.get(existing.Reservation__c).add(existing.JournalSubType.Name);
        }

        List<TransactionJournal> journals = new List<TransactionJournal>();
        for(Reservation__c record : candidates){
            LoyaltyProgramMember member = memberByAccountId.get(record.Guest__c);
            if(member == null) continue;
            Set<String> journaled = journaledSubTypesByReservation.containsKey(record.Id)
                ? journaledSubTypesByReservation.get(record.Id) : new Set<String>();
            Boolean hasCheckedIn  = journaled.contains(TransactionJournalConstants.SUBTYPE_CHECKED_IN);
            Boolean hasCheckedOut = journaled.contains(TransactionJournalConstants.SUBTYPE_CHECKED_OUT);

            if(record.Reservation_Status__c == CHECKED_IN && !hasCheckedIn){
                journals.add(buildJournal(record, member, program, accrualType, checkedInSubType, System.now(), null));
            }
            if(record.Reservation_Status__c == CHECKED_OUT){
                // Mid-stay enrolment catch-up: the guest was not a member at check-in, so that journal was never written
                if(!hasCheckedIn){
                    journals.add(buildJournal(record, member, program, accrualType, checkedInSubType, toCheckInActivityDate(record), null));
                }
                if(!hasCheckedOut){
                    journals.add(buildJournal(record, member, program, accrualType, checkedOutSubType, System.now(), record.TotalUSD__c));
                }
            }
        }
        if(journals.isEmpty()) return;

        DatabaseUtils.SObjectDmlResults results = DatabaseUtils.insertSObjects(journals, false);
        for(SObject failed : results.mapSObjectsFailureWithErrors.keySet()){
            System.debug(LoggingLevel.ERROR, '[ReservationTriggerHandler] TransactionJournal insert failed for reservation '
                + ((TransactionJournal) failed).Reservation__c + ': ' + results.mapSObjectsFailureWithErrors.get(failed));
        }
    }

    // Builds one Pending accrual journal for the given reservation, member and sub type.
    private TransactionJournal buildJournal(Reservation__c record, LoyaltyProgramMember member, LoyaltyProgram program,
                                            JournalType journalType, JournalSubType subType, Datetime activityDate, Decimal amount){
        return new TransactionJournal(
            Reservation__c    = record.Id,
            ActivityDate      = activityDate,
            Status            = TransactionJournalConstants.STATUS_PENDING,
            MemberId          = member.Id,
            LoyaltyProgramId  = program.Id,
            JournalTypeId     = journalType.Id,
            JournalSubTypeId  = subType.Id,
            TransactionAmount = amount
        );
    }

    // Backdates a catch-up Checked In journal to the arrival date (start of day); falls back to now when it is missing.
    private Datetime toCheckInActivityDate(Reservation__c record){
        if(record.Arrival_Date__c == null) return System.now();
        return Datetime.newInstance(record.Arrival_Date__c, Time.newInstance(0, 0, 0, 0));
    }

}
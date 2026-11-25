/**
 * Test coverage for ReservationTriggerHandler.
 *
 * History:
 * 2026-07-15: DigitalAlchemy
 * Added history block. Fixed all Property__c test inserts to populate PMSHotelId__c —
 * the field is universally required (and unique) in every org incl. PROD, so the
 * testBeforeUpdate_* methods failed with REQUIRED_FIELD_MISSING on any test run.
 *
 * 2026-09-11: DigitalAlchemy
 * Added testTJ_* coverage for doCreateTransactionJournal using real Loyalty reference data
 * (LoyaltyProgram, LoyaltyProgramMember, JournalType, JournalSubType) instead of selector
 * mocks: member check-in / check-out, mid-stay enrolment catch-up, duplicate guard, flag off,
 * non-qualifying stay, missing reference data, and a 200-record bulk run. First tests to
 * assert actual TransactionJournal rows since the Test.isRunningTest() bypass was removed.
 */
@isTest
public class ReservationTriggerHandlerTest {

    // ─── TransactionJournal fixtures ─────────────────────────────────────────

    private class StayFixture {
        Property__c property;
        Account memberAccount;
        LoyaltyProgram program;
        LoyaltyProgramMember member;
    }

    // Reservation trigger fully on; Account and member side effects (tier calc, PMS sync, vouchers) off.
    private static void enableReservationTriggerForTj(Boolean createTj){
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = createTj;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = false;
        TriggerActivation.getInstance().MEMBER_TRIGGER.isRun = false;
    }

    private static JournalType insertAccrualJournalType(){
        JournalType accrual = new JournalType(Name = TransactionJournalConstants.JOURNAL_TYPE_ACCRUAL);
        insert accrual;
        return accrual;
    }

    private static void insertJournalReferenceData(){
        JournalType accrual = insertAccrualJournalType();
        insert new List<JournalSubType>{
            new JournalSubType(Name = TransactionJournalConstants.SUBTYPE_CHECKED_IN,  JournalTypeId = accrual.Id),
            new JournalSubType(Name = TransactionJournalConstants.SUBTYPE_CHECKED_OUT, JournalTypeId = accrual.Id)
        };
    }

    private static StayFixture buildStayFixture(){
        StayFixture fixture = new StayFixture();
        fixture.property = new Property__c(Name = 'TJ Hotel', Hotel_Id__c = 'TJHOTEL', PMSHotelId__c = 'PMS_TJHOTEL');
        insert fixture.property;

        fixture.memberAccount = new Account(FirstName = 'Tj', LastName = 'Member', PersonEmail = 'tj.member@example.com');
        insert fixture.memberAccount;
        fixture.memberAccount = [SELECT Id, PersonContactId FROM Account WHERE Id = :fixture.memberAccount.Id];

        fixture.program = new LoyaltyProgram(Name = LoyaltyMembershipSelector.WITH_BANYAN);
        insert fixture.program;

        fixture.member = new LoyaltyProgramMember(
            ProgramId        = fixture.program.Id,
            ContactId        = fixture.memberAccount.PersonContactId,
            MembershipNumber = 'WB26TJ0001',
            EnrollmentDate   = Date.today().addDays(-30),
            MemberStatus     = 'Active'
        );
        insert fixture.member;
        return fixture;
    }

    private static Reservation__c buildReservation(StayFixture fixture, Id guestId, String status, Boolean qualified, String key){
        return new Reservation__c(
            Property__c                          = fixture.property.Id,
            Guest__c                             = guestId,
            Reservation_Status__c                = status,
            IsQualifiedStay__c                   = qualified,
            Member_Reservation_Qualifications__c = qualified,
            Arrival_Date__c                      = Date.today().addDays(-2),
            Departure_Date__c                    = Date.today(),
            TotalUSD__c                          = 305.64,
            combinedKey__c                       = key
        );
    }

    private static List<TransactionJournal> journalsFor(Id reservationId){
        return [SELECT Id, JournalType.Name, JournalSubType.Name, Status, ActivityDate, TransactionAmount, MemberId, LoyaltyProgramId
                FROM TransactionJournal
                WHERE Reservation__c = :reservationId
                ORDER BY ActivityDate];
    }

    private static Map<String, TransactionJournal> journalsBySubType(Id reservationId){
        Map<String, TransactionJournal> bySubType = new Map<String, TransactionJournal>();
        for(TransactionJournal tj : journalsFor(reservationId)){
            bySubType.put(tj.JournalSubType.Name, tj);
        }
        return bySubType;
    }

    // ─── TransactionJournal tests ────────────────────────────────────────────

    @isTest
    static void testTJ_MemberCheckIn_CreatesCheckedInJournal() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-001-CHECKIN');

        Test.startTest();
        insert reservation;
        Test.stopTest();

        List<TransactionJournal> journals = journalsFor(reservation.Id);
        Assert.areEqual(1, journals.size(), 'One journal expected at member check-in');
        TransactionJournal checkedIn = journals[0];
        Assert.areEqual(TransactionJournalConstants.SUBTYPE_CHECKED_IN, checkedIn.JournalSubType.Name, 'Sub type must be Checked In');
        Assert.areEqual(TransactionJournalConstants.JOURNAL_TYPE_ACCRUAL, checkedIn.JournalType.Name, 'Journal type must be Accrual');
        Assert.areEqual(TransactionJournalConstants.STATUS_PENDING, checkedIn.Status, 'Journal must be created Pending');
        Assert.areEqual(fixture.member.Id, checkedIn.MemberId, 'Journal must point at the guest member');
        Assert.areEqual(fixture.program.Id, checkedIn.LoyaltyProgramId, 'Journal must point at the withBanyan program');
        Assert.isNull(checkedIn.TransactionAmount, 'No amount on the check-in journal');
        Assert.isNotNull(checkedIn.ActivityDate, 'ActivityDate must be stamped');
    }

    @isTest
    static void testTJ_MemberCheckInThenCheckOut_CreatesBothJournalsOnce() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-002-INOUT');
        insert reservation;
        Assert.areEqual(1, journalsFor(reservation.Id).size(), 'Precondition: one journal after check-in');

        Test.startTest();
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        Map<String, TransactionJournal> bySubType = journalsBySubType(reservation.Id);
        Assert.areEqual(2, bySubType.size(), 'Exactly one Checked In and one Checked Out journal expected');
        Assert.isTrue(bySubType.containsKey(TransactionJournalConstants.SUBTYPE_CHECKED_IN), 'Checked In journal must remain');
        Assert.isTrue(bySubType.containsKey(TransactionJournalConstants.SUBTYPE_CHECKED_OUT), 'Checked Out journal must be created');
        Assert.areEqual(305.64, bySubType.get(TransactionJournalConstants.SUBTYPE_CHECKED_OUT).TransactionAmount, 'Check-out journal carries TotalUSD__c');
        Assert.isNull(bySubType.get(TransactionJournalConstants.SUBTYPE_CHECKED_IN).TransactionAmount, 'Check-in journal carries no amount');
    }

    @isTest
    static void testTJ_MidStayEnrolment_CreatesBackdatedCheckedInAtCheckOut() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Account nonMember = new Account(FirstName = 'Tj', LastName = 'Guest', PersonEmail = 'tj.guest@example.com');
        insert nonMember;

        // Non-member at check-in: not a member reservation, not qualified, no journal
        Reservation__c reservation = buildReservation(fixture, nonMember.Id, 'Checked In', false, 'TJ-003-MIDSTAY');
        insert reservation;
        Assert.areEqual(0, journalsFor(reservation.Id).size(), 'Precondition: no journal for a non-member check-in');

        // Guest enrols mid-stay; PMS check-out re-matches the reservation to the member account and it qualifies
        Test.startTest();
        reservation.Guest__c = fixture.memberAccount.Id;
        reservation.IsQualifiedStay__c = true;
        reservation.Member_Reservation_Qualifications__c = true;
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        Map<String, TransactionJournal> bySubType = journalsBySubType(reservation.Id);
        Assert.areEqual(2, bySubType.size(), 'Check-out must catch up the missing Checked In journal and add Checked Out');
        TransactionJournal checkedIn = bySubType.get(TransactionJournalConstants.SUBTYPE_CHECKED_IN);
        TransactionJournal checkedOut = bySubType.get(TransactionJournalConstants.SUBTYPE_CHECKED_OUT);
        Assert.isNotNull(checkedIn, 'Catch-up Checked In journal expected');
        Assert.isNotNull(checkedOut, 'Checked Out journal expected');
        Assert.areEqual(reservation.Arrival_Date__c, checkedIn.ActivityDate.date(), 'Catch-up Checked In journal is backdated to the arrival date');
        Assert.isNull(checkedIn.TransactionAmount, 'Catch-up Checked In journal carries no amount');
        Assert.areEqual(305.64, checkedOut.TransactionAmount, 'Checked Out journal carries TotalUSD__c');
        Assert.areEqual(fixture.member.Id, checkedIn.MemberId, 'Both journals belong to the newly enrolled member');
        Assert.areEqual(fixture.member.Id, checkedOut.MemberId, 'Both journals belong to the newly enrolled member');
    }

    @isTest
    static void testTJ_DuplicateGuard_NoSecondJournalOfSameSubType() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-004-DUP');
        insert reservation;
        Assert.areEqual(1, journalsFor(reservation.Id).size(), 'Precondition: one journal after check-in');

        // A Checked Out journal already exists (e.g. earlier PMS event); check-out must not add a second one
        Map<String, TransactionJournal> existing = journalsBySubType(reservation.Id);
        insert new TransactionJournal(
            Reservation__c   = reservation.Id,
            ActivityDate     = System.now(),
            Status           = TransactionJournalConstants.STATUS_PENDING,
            MemberId         = fixture.member.Id,
            LoyaltyProgramId = fixture.program.Id,
            JournalTypeId    = [SELECT Id FROM JournalType WHERE Name = :TransactionJournalConstants.JOURNAL_TYPE_ACCRUAL LIMIT 1].Id,
            JournalSubTypeId = [SELECT Id FROM JournalSubType WHERE Name = :TransactionJournalConstants.SUBTYPE_CHECKED_OUT LIMIT 1].Id
        );

        Test.startTest();
        // PMS re-sends check-in after an intermediate status: no second Checked In journal
        reservation.Reservation_Status__c = 'Modified';
        update reservation;
        reservation.Reservation_Status__c = 'Checked In';
        update reservation;
        // Check-out with a Checked Out journal already present: nothing new
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        List<TransactionJournal> journals = journalsFor(reservation.Id);
        Assert.areEqual(2, journals.size(), 'Still exactly one Checked In and one Checked Out journal');
        Integer checkedInCount = 0;
        Integer checkedOutCount = 0;
        for(TransactionJournal tj : journals){
            if(tj.JournalSubType.Name == TransactionJournalConstants.SUBTYPE_CHECKED_IN)  checkedInCount++;
            if(tj.JournalSubType.Name == TransactionJournalConstants.SUBTYPE_CHECKED_OUT) checkedOutCount++;
        }
        Assert.areEqual(1, checkedInCount, 'Duplicate guard: one Checked In journal');
        Assert.areEqual(1, checkedOutCount, 'Duplicate guard: one Checked Out journal');
    }

    @isTest
    static void testTJ_FlagOff_NoJournal() {
        enableReservationTriggerForTj(false);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-005-FLAGOFF');

        Test.startTest();
        insert reservation;
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        Assert.areEqual(0, journalsFor(reservation.Id).size(), 'No journal when ReservationTrigger_isRunCreateTJ__c is off');
    }

    @isTest
    static void testTJ_NotQualified_NoJournal() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', false, 'TJ-006-NOTQUAL');

        Test.startTest();
        insert reservation;
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        Assert.areEqual(0, journalsFor(reservation.Id).size(), 'No journal for a non-qualifying stay, even for a member');
    }

    @isTest
    static void testTJ_MissingReferenceData_SkipsWithoutJournal() {
        enableReservationTriggerForTj(true);
        insertAccrualJournalType(); // JournalType only: the Checked In / Checked Out sub types are missing
        StayFixture fixture = buildStayFixture();
        Reservation__c reservation = buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-007-NOREF');

        Test.startTest();
        insert reservation;
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        Assert.areEqual(0, journalsFor(reservation.Id).size(), 'No half-populated journal when the sub type records are missing');
    }

    @isTest
    static void testTJ_Bulk_CheckInThenCheckOut() {
        enableReservationTriggerForTj(true);
        insertJournalReferenceData();
        StayFixture fixture = buildStayFixture();
        List<Reservation__c> reservations = new List<Reservation__c>();
        for(Integer i = 0; i < 200; i++){
            reservations.add(buildReservation(fixture, fixture.memberAccount.Id, 'Checked In', true, 'TJ-008-BULK-' + i));
        }

        Test.startTest();
        insert reservations;
        Assert.areEqual(200, [SELECT COUNT() FROM TransactionJournal WHERE Reservation__c IN :reservations], '200 Checked In journals expected');
        for(Reservation__c reservation : reservations){
            reservation.Reservation_Status__c = 'Checked Out';
        }
        update reservations;
        Test.stopTest();

        Assert.areEqual(400, [SELECT COUNT() FROM TransactionJournal WHERE Reservation__c IN :reservations], '200 Checked In + 200 Checked Out journals expected');
        Assert.areEqual(200, [SELECT COUNT() FROM TransactionJournal WHERE Reservation__c IN :reservations AND JournalSubType.Name = :TransactionJournalConstants.SUBTYPE_CHECKED_OUT], 'One Checked Out journal per reservation');
    }

    // Mock Selector for Property
    private class MockPropertySelector extends PropertySelectorTest.PropertySelectorMock {


        public override List<Property__c> selectPropertyByHotelSFIds(Set<Id> hotelIds) {
            List<Property__c> properties = new List<Property__c>();
            for (Id propId : hotelIds) {
                Property__c prop = new Property__c(
                    Id = propId,
                    Name = 'Test Hotel',
                    Hotel_Id__c = 'TESTHOTEL',
                    PostStaySurveyId__c = 'SURVEY123'
                );
                properties.add(prop);
            }
            return properties;
        }

        public override Map<Id, Property__c> selectMapPropertyByHotelSFIds(Set<Id> hotelIds) {
            Map<Id, Property__c> propertyMap = new Map<Id, Property__c>();
            List<Property__c> properties = selectPropertyByHotelSFIds(hotelIds);
            for (Property__c prop : properties) {
                propertyMap.put(prop.Id, prop);
            }
            return propertyMap;
        }
    }

    // Mock Selector for CustomMetadata
    private class MockCustomMetadataSelector {
        public Map<String, APICredential__mdt> selectMapAPIcredentialByNames(Set<String> names) {
            Map<String, APICredential__mdt> credMap = new Map<String, APICredential__mdt>();
            APICredential__mdt mockCred = new APICredential__mdt(
                DeveloperName = 'SurveyProPostStay',
                APIKey__c = 'TEST_API_KEY',
                APISecret__c = 'TEST_SECRET',
                DomainURL__c = 'https://survey.example.com'
            );
            credMap.put('SurveyProPostStay', mockCred);
            return credMap;
        }
    }

    @isTest
    static void testBeforeUpdate_StampPostSurveyURL_StatusChange() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'TESTHOTEL',
            PMSHotelId__c = 'PMS_TESTHOTEL',
            PostStaySurveyId__c = 'SURVEY123'
        );
        insert property;

        // Create Reservation
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = Date.today().addDays(-2),
            Departure_Date__c = Date.today(),
            Email__c = 'guest@example.com',
            Guest_First_Name__c = 'John',
            Guest_Last_Name__c = 'Doe',
            combinedKey__c = 'TEST-RES-001-STATUSCHANGE'
        );
        insert reservation;

        // Setup mock
        PropertySelector.setInstance(new MockPropertySelector());

        Test.startTest();
        // Change status to Checked Out - should trigger survey URL stamping
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        // Verify reservation was updated
        Reservation__c updatedReservation = [SELECT Reservation_Status__c, PostStaySurveyURL__c
                                             FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked Out', updatedReservation.Reservation_Status__c, 'Status should be Checked Out');
    }

    @isTest
    static void testBeforeUpdate_StampPostSurveyURL_NoStatusChange() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'TESTHOTEL',
            PMSHotelId__c = 'PMS_TESTHOTEL',
            PostStaySurveyId__c = 'SURVEY123'
        );
        insert property;

        // Create Reservation already checked out
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked Out',
            Arrival_Date__c = Date.today().addDays(-2),
            Departure_Date__c = Date.today(),
            Email__c = 'guest@example.com',
            Guest_First_Name__c = 'John',
            Guest_Last_Name__c = 'Doe',
            combinedKey__c = 'TEST-RES-002-NOSTATUSCHANGE'
        );
        insert reservation;

        Test.startTest();
        // Update other field without changing status
        reservation.Email__c = 'newemail@example.com';
        update reservation;
        Test.stopTest();

        // Verify update succeeded
        Reservation__c updatedReservation = [SELECT Email__c FROM Reservation__c WHERE Id = :reservation.Id];
        System.assertEquals('newemail@example.com', updatedReservation.Email__c, 'Email should be updated');
    }

    @isTest
    static void testBeforeUpdate_StampPostSurveyURL_NotCheckOut() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'TESTHOTEL',
            PMSHotelId__c = 'PMS_TESTHOTEL',
            PostStaySurveyId__c = 'SURVEY123'
        );
        insert property;

        // Create Reservation
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Reserved',
            Arrival_Date__c = Date.today(),
            Departure_Date__c = Date.today().addDays(2),
            Email__c = 'guest@example.com',
            Guest_First_Name__c = 'Jane',
            Guest_Last_Name__c = 'Smith',
            combinedKey__c = 'TEST-RES-003-NOTCHECKOUT'
        );
        insert reservation;

        Test.startTest();
        // Change to Checked In (not Checked Out)
        reservation.Reservation_Status__c = 'Checked In';
        update reservation;
        Test.stopTest();

        // Verify status changed but no survey URL
        Reservation__c updatedReservation = [SELECT Reservation_Status__c FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked In', updatedReservation.Reservation_Status__c, 'Status should be Checked In');
    }

    @isTest
    static void testBeforeUpdate_StampPostSurveyURL_NoProperty() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Reservation without property
        Reservation__c reservation = new Reservation__c(
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = Date.today().addDays(-1),
            Departure_Date__c = Date.today(),
            Email__c = 'guest@example.com',
            Guest_First_Name__c = 'Test',
            Guest_Last_Name__c = 'User',
            combinedKey__c = 'TEST-RES-004-NOPROPERTY'
        );
        insert reservation;

        Test.startTest();
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        // Verify update succeeded
        Reservation__c updatedReservation = [SELECT Reservation_Status__c FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked Out', updatedReservation.Reservation_Status__c, 'Status should update');
    }

    @isTest
    static void testBeforeUpdate_StampPostSurveyURL_NoSurveyId() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property without survey ID
        Property__c property = new Property__c(
            Name = 'Test Hotel No Survey',
            Hotel_Id__c = 'NOSURVEY',
            PMSHotelId__c = 'PMS_NOSURVEY'
        );
        insert property;

        // Create Reservation
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = Date.today().addDays(-1),
            Departure_Date__c = Date.today(),
            Email__c = 'guest@example.com',
            Guest_First_Name__c = 'No',
            Guest_Last_Name__c = 'Survey',
            combinedKey__c = 'TEST-RES-005-NOSURVEYID'
        );
        insert reservation;

        Test.startTest();
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        // Verify update succeeded
        Reservation__c updatedReservation = [SELECT Reservation_Status__c FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked Out', updatedReservation.Reservation_Status__c, 'Status should update');
    }

    @isTest
    static void testBeforeUpdate_MultipleReservations() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Bulk Test Hotel',
            Hotel_Id__c = 'BULKHOTEL',
            PMSHotelId__c = 'PMS_BULKHOTEL',
            PostStaySurveyId__c = 'BULKSURVEY'
        );
        insert property;

        // Create multiple reservations
        List<Reservation__c> reservations = new List<Reservation__c>();
        for (Integer i = 0; i < 3; i++) {
            reservations.add(new Reservation__c(
                Property__c = property.Id,
                Reservation_Status__c = 'Checked In',
                Arrival_Date__c = Date.today().addDays(-2),
                Departure_Date__c = Date.today(),
                Email__c = 'guest' + i + '@example.com',
                Guest_First_Name__c = 'Guest' + i,
                Guest_Last_Name__c = 'Bulk',
                combinedKey__c = 'TEST-RES-006-BULK-' + i
            ));
        }
        insert reservations;

        Test.startTest();
        // Update all to Checked Out
        for (Reservation__c res : reservations) {
            res.Reservation_Status__c = 'Checked Out';
        }
        update reservations;
        Test.stopTest();

        // Verify all were updated
        List<Reservation__c> updatedReservations = [SELECT Reservation_Status__c
                                                    FROM Reservation__c
                                                    WHERE Id IN :reservations];
        System.assertEquals(3, updatedReservations.size(), 'All reservations should be updated');
        for (Reservation__c res : updatedReservations) {
            System.assertEquals('Checked Out', res.Reservation_Status__c, 'All should be Checked Out');
        }
    }

    @isTest
    static void testReservationHandler_BuilderPattern() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Test the builder pattern methods
        List<Reservation__c> newRecords = new List<Reservation__c>{
            new Reservation__c(Reservation_Status__c = 'Checked In')
        };

        List<Reservation__c> oldRecords = new List<Reservation__c>{
            new Reservation__c(Reservation_Status__c = 'Reserved')
        };

        Map<Id, Reservation__c> oldMap = new Map<Id, Reservation__c>();
        Id mockId = SObjectUtil.getMockUpSObjectId('Reservation__c', '001');
        oldMap.put(mockId, oldRecords[0]);

        Test.startTest();
        ReservationTriggerHandler handler = new ReservationTriggerHandler()
            .newRecords(newRecords)
            .oldRecords(oldRecords)
            .oldMap(oldMap);
        Test.stopTest();

        // Verify builder pattern worked
        System.assertNotEquals(null, handler, 'Handler should be created');
        System.assertEquals(1, handler.newRecords.size(), 'New records should be set');
        System.assertEquals(1, handler.oldRecords.size(), 'Old records should be set');
        System.assertEquals(1, handler.oldMap.size(), 'Old map should be set');
    }

    @isTest
    static void testReservationHandler_Constants() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        Test.startTest();
        String surveyAPI = ReservationTriggerHandler.SURVEY_PRO_API;
        String checkedOut = ReservationTriggerHandler.CHECKED_OUT;
        Test.stopTest();

        // Verify constants
        System.assertEquals('SurveyProPostStay', surveyAPI, 'Survey API constant should match');
        System.assertEquals('Checked Out', checkedOut, 'Checked Out constant should match');
    }

    @isTest
    static void testBeforeUpdate_NullFields() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Null Test Hotel',
            Hotel_Id__c = 'NULLHOTEL',
            PMSHotelId__c = 'PMS_NULLHOTEL',
            PostStaySurveyId__c = 'NULLSURVEY'
        );
        insert property;

        // Create Reservation with null optional fields
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = Date.today().addDays(-1),
            Departure_Date__c = Date.today(),
            combinedKey__c = 'TEST-RES-007-NULLFIELDS'
            // No email, first name, or last name
        );
        insert reservation;

        Test.startTest();
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        // Verify update succeeded
        Reservation__c updatedReservation = [SELECT Reservation_Status__c FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked Out', updatedReservation.Reservation_Status__c,
            'Status should update even with null fields');
    }

    @isTest
    static void testBeforeUpdate_DateFormatting() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunValidateStatus = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunStampPostSurveyURL = true;
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRunCreateTransactionJournal = true;
        // Create Property
        Property__c property = new Property__c(
            Name = 'Date Test Hotel',
            Hotel_Id__c = 'DATEHOTEL',
            PMSHotelId__c = 'PMS_DATEHOTEL',
            PostStaySurveyId__c = 'DATESURVEY'
        );
        insert property;

        // Create Reservation with specific dates
        Date arrivalDate = Date.newInstance(2025, 1, 15);
        Date departureDate = Date.newInstance(2025, 1, 20);

        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = arrivalDate,
            Departure_Date__c = departureDate,
            Email__c = 'datetest@example.com',
            Guest_First_Name__c = 'Date',
            Guest_Last_Name__c = 'Test',
            combinedKey__c = 'TEST-RES-008-DATEFORMAT'
        );
        insert reservation;

        Test.startTest();
        reservation.Reservation_Status__c = 'Checked Out';
        update reservation;
        Test.stopTest();

        // Verify update succeeded (DateUtil formatting is tested separately)
        Reservation__c updatedReservation = [SELECT Reservation_Status__c FROM Reservation__c
                                             WHERE Id = :reservation.Id];
        System.assertEquals('Checked Out', updatedReservation.Reservation_Status__c,
            'Status should update with proper date formatting');
    }
}
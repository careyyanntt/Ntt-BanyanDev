@isTest
private class ReservationTotalRateAmountBatchTest {

    @TestSetup
    static void setupTestData() {
        LoyaltyProgram program = new LoyaltyProgram(Name = LoyaltyMembershipSelector.WITH_BANYAN);
        insert program;

        Property__c property = new Property__c(Name = 'TestHotel', Hotel_Id__c = 'TESTHOTEL', PMSHotelId__c = 'PMS_TESTHOTEL');
        insert property;

        Account memberAccount = new Account(FirstName = 'Test', LastName = 'Member', PersonEmail = 'test.member@example.com');
        insert memberAccount;
        memberAccount = [SELECT Id, PersonContactId FROM Account WHERE Id = : memberAccount.Id];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId        = program.Id,
            ContactId        = memberAccount.PersonContactId,
            MembershipNumber = 'WB26000000001',
            EnrollmentDate   = Date.today().addDays(-30),
            MemberStatus     = 'Active'
        );
        insert member;

        Reservation__c reservation = new Reservation__c(
            Property__c                          = property.Id,
            Guest__c                             = memberAccount.Id,
            Reservation_Status__c                = 'Checked In',
            IsQualifiedStay__c                   = true,
            Member_Reservation_Qualifications__c = true,
            Arrival_Date__c                      = Date.today().addDays(-2),
            Departure_Date__c                    = Date.today(),
            TotalUSD__c                          = 100.00,
            combinedKey__c                       = '001-CHECKIN'
        );
        insert reservation;

        Reservation_Line_Item__c reservationLineItem = new Reservation_Line_Item__c();
        reservationLineItem.Reservation__c = reservation.Id;
        reservationLineItem.Combined_Key__c = reservation.Id + '_01';
        reservationLineItem.Total_Rate_Before_Tax__c = 55.55;
        insert reservationLineItem;
    }

    @isTest
    static void testMethod1() {
        ReservationTotalRateAmountBatch b = new ReservationTotalRateAmountBatch();
        Database.executeBatch(b);
    }
}
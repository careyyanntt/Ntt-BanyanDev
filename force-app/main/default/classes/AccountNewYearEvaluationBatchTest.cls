@isTest
public class AccountNewYearEvaluationBatchTest {
    @isTest
    static void testBatch_1() {
        Account testAccount = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'test.user@example.com'
        );
        insert testAccount;

        Contact testContact = [select Id from contact where AccountId =: testAccount.Id];

        LoyaltyProgram program = new LoyaltyProgram(
            Name = 'Test Program'
        );
        insert program;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id,
            ContactId = testContact.Id,
            MembershipNumber = 'TEST001',
            EnrollmentDate = Date.today().addDays(-60)
        );
        insert member;

        Property__c property = new Property__c(Name = 'SNG Property', Hotel_Id__c = 'SNGHOTEL', PMSHotelId__c = 'SNGHOTEL');
        insert property;

        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Guest__c = testAccount.Id,
            Reservation_Status__c = 'Checked Out',
            Arrival_Date__c = Date.today().addDays(-30),
            Departure_Date__c = Date.today().addDays(-29),
            Guest_First_Name__c = 'Test',
            Guest_Last_Name__c = 'User',
            combinedKey__c = 'TEST-RES-SELECTOR-001',
            IsQualifiedStay__c = true,
            NoOfNightsVerified__c = 1,
            TotalUSDVerified__c = 1.00
        );
        insert reservation;

        Test.startTest();
        AccountNewYearEvaluationBatch batch = new AccountNewYearEvaluationBatch();
        Database.executeBatch(batch);
        Test.stopTest();
    }

    @isTest
    static void testBatch_2() {
        Account testAccount = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'test.user@example.com'
        );
        insert testAccount;

        Contact testContact = [select Id from contact where AccountId =: testAccount.Id];

        LoyaltyProgram program = new LoyaltyProgram(
            Name = 'Test Program'
        );
        insert program;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id,
            ContactId = testContact.Id,
            MembershipNumber = 'TEST001',
            EnrollmentDate = Date.today().addDays(-600)
        );
        insert member;

        Property__c property = new Property__c(Name = 'SNG Property', Hotel_Id__c = 'SNGHOTEL', PMSHotelId__c = 'SNGHOTEL');
        insert property;

        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Guest__c = testAccount.Id,
            Reservation_Status__c = 'Checked Out',
            Arrival_Date__c = Date.today().addDays(-400),
            Departure_Date__c = Date.today().addDays(-399),
            Guest_First_Name__c = 'Test',
            Guest_Last_Name__c = 'User',
            combinedKey__c = 'TEST-RES-SELECTOR-001',
            IsQualifiedStay__c = true,
            NoOfNightsVerified__c = 1,
            TotalUSDVerified__c = 1.00
        );
        insert reservation;

        Test.startTest();
        AccountNewYearEvaluationBatch batch = new AccountNewYearEvaluationBatch();
        Database.executeBatch(batch);
        Test.stopTest();
    }
}
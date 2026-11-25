/**
 * Test coverage for ResendEnrollmentNotificationService.
 * Verifies the Pending Activation → Inactive → Pending Activation status toggle
 * used to re-fire the Marketing Cloud Journey Builder enrollment event,
 * and all validation guard paths.
 *
 * @group Enrollment
 * @see ResendEnrollmentNotificationService
 *
 * History:
 * 2026-06-19: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
public with sharing class ResendEnrollmentNotificationServiceTest {

    // ─── Test Setup ──────────────────────────────────────────────────────────

    @TestSetup
    static void initializeData() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Account acct = new Account(
            FirstName   = 'Resend',
            LastName    = 'TestMember',
            PersonEmail = 'resend.test@example.com'
        );
        insert acct;
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    private static LoyaltyProgramMember buildAndInsertMember(Id programId, Id contactId, String memberStatus, String membershipNumber) {
        LoyaltyProgramMember m = new LoyaltyProgramMember(
            ProgramId         = programId,
            ContactId         = contactId,
            EnrollmentDate    = System.today(),
            MemberStatus      = memberStatus,
            MembershipNumber  = membershipNumber,
            RegisterDate__c   = System.today(),
            RegisterSource__c = 'Employee Portal'
        );
        insert m;
        return m;
    }

    // ─── Test Methods ────────────────────────────────────────────────────────

    @isTest
    static void testResendNotification_Success() {
        Id programId = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1].Id;
        Account acct = [SELECT PersonContactId FROM Account WHERE PersonEmail = 'resend.test@example.com' LIMIT 1];
        LoyaltyProgramMember member = buildAndInsertMember(programId, acct.PersonContactId, 'Pending Activation', 'WB26RTEST001');

        Test.startTest();
        ResendEnrollmentNotificationService.NotificationResult result =
            ResendEnrollmentNotificationService.resendNotification(member.Id);
        Test.stopTest();

        Assert.isTrue(result.success, 'Expected success for Pending Activation member with email');
        Assert.areEqual('Enrollment notification re-sent successfully.', result.message, 'Unexpected success message');

        LoyaltyProgramMember updated = [SELECT MemberStatus FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.areEqual('Pending Activation', updated.MemberStatus, 'Final status should be restored to Pending Activation after toggle');
    }

    @isTest
    static void testResendNotification_WrongStatus() {
        Id programId = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1].Id;
        Account acct = [SELECT PersonContactId FROM Account WHERE PersonEmail = 'resend.test@example.com' LIMIT 1];
        LoyaltyProgramMember member = buildAndInsertMember(programId, acct.PersonContactId, 'Active', 'WB26RTEST002');

        Test.startTest();
        ResendEnrollmentNotificationService.NotificationResult result =
            ResendEnrollmentNotificationService.resendNotification(member.Id);
        Test.stopTest();

        Assert.isFalse(result.success, 'Expected failure for Active member');
        Assert.isTrue(result.message.contains('Pending Activation'), 'Error message should reference the required status');
    }

    @isTest
    static void testResendNotification_NoEmail() {
        Id programId = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1].Id;

        Account noEmailAcct = new Account(FirstName = 'No', LastName = 'Email');
        insert noEmailAcct;
        noEmailAcct = [SELECT PersonContactId FROM Account WHERE Id = :noEmailAcct.Id];

        LoyaltyProgramMember member = buildAndInsertMember(programId, noEmailAcct.PersonContactId, 'Pending Activation', 'WB26RTEST003');

        Test.startTest();
        ResendEnrollmentNotificationService.NotificationResult result =
            ResendEnrollmentNotificationService.resendNotification(member.Id);
        Test.stopTest();

        Assert.isFalse(result.success, 'Expected failure when contact has no email');
        Assert.isTrue(result.message.contains('email'), 'Error message should mention email');
    }

    @isTest
    static void testResendNotification_MemberNotFound() {
        Id fakeId = Id.valueOf(Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001');

        Test.startTest();
        ResendEnrollmentNotificationService.NotificationResult result =
            ResendEnrollmentNotificationService.resendNotification(fakeId);
        Test.stopTest();

        Assert.isFalse(result.success, 'Expected failure for non-existent member');
        Assert.isNotNull(result.message, 'Error message should be populated');
    }
}
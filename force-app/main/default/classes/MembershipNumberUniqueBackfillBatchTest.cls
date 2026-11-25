/**
 * Tests for MembershipNumberUniqueBackfillBatch.
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
private class MembershipNumberUniqueBackfillBatchTest {

    @TestSetup
    static void setup(){
        Account acc1 = new Account(FirstName = 'Backfill', LastName = 'MemberOne', PersonEmail = 'backfill.one@example.com');
        Account acc2 = new Account(FirstName = 'Backfill', LastName = 'MemberTwo', PersonEmail = 'backfill.two@example.com');
        insert new List<Account>{ acc1, acc2 };

        Map<Id, Account> accountsWithContact = new Map<Id, Account>([
            SELECT Id, PersonContactId FROM Account WHERE Id IN :new List<Account>{ acc1, acc2 }
        ]);

        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        insert new List<LoyaltyProgramMember>{
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = accountsWithContact.get(acc1.Id).PersonContactId,
                MembershipNumber = 'WB260000001',
                EnrollmentDate = System.Today(),
                MemberStatus = 'Pending Activation'
            ),
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = accountsWithContact.get(acc2.Id).PersonContactId,
                MembershipNumber = 'WB260000002',
                EnrollmentDate = System.Today(),
                MemberStatus = 'Pending Activation'
            )
        };
    }

    @isTest
    static void testBackfill_PopulatesUniqueFieldFromMembershipNumber(){
        List<LoyaltyProgramMember> before = [SELECT Id, MembershipNumber, MembershipNumberUnique__c FROM LoyaltyProgramMember];
        for (LoyaltyProgramMember m : before) {
            Assert.isNull(m.MembershipNumberUnique__c, 'Precondition: MembershipNumberUnique__c should start blank.');
        }

        Test.startTest();
        Database.executeBatch(new MembershipNumberUniqueBackfillBatch());
        Test.stopTest();

        List<LoyaltyProgramMember> after = [SELECT Id, MembershipNumber, MembershipNumberUnique__c FROM LoyaltyProgramMember];
        Assert.areEqual(2, after.size(), 'Both seeded members should still exist.');
        for (LoyaltyProgramMember m : after) {
            Assert.areEqual(m.MembershipNumber, m.MembershipNumberUnique__c, 'MembershipNumberUnique__c should mirror MembershipNumber after backfill.');
        }
    }

    @isTest
    static void testBackfill_AlreadyBackfilledRecordsAreSkipped(){
        List<LoyaltyProgramMember> members = [SELECT Id, MembershipNumber FROM LoyaltyProgramMember ORDER BY MembershipNumber];
        members[0].MembershipNumberUnique__c = members[0].MembershipNumber;
        update members[0];

        Test.startTest();
        Database.executeBatch(new MembershipNumberUniqueBackfillBatch());
        Test.stopTest();

        List<LoyaltyProgramMember> after = [SELECT Id, MembershipNumber, MembershipNumberUnique__c FROM LoyaltyProgramMember ORDER BY MembershipNumber];
        for (LoyaltyProgramMember m : after) {
            Assert.areEqual(m.MembershipNumber, m.MembershipNumberUnique__c, 'All records, including the already-backfilled one, should have MembershipNumberUnique__c populated.');
        }
    }
}
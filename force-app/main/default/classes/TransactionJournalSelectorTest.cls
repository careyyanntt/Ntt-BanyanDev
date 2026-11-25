/**
 * Test coverage for TransactionJournalSelector against the real implementation.
 * Deliberately does not mock the selector: this is the only suite that proves the SOQL
 * itself works for the running user, which selector-mocking caller suites never do.
 *
 * History:
 * 2026-09-11: DigitalAlchemy
 * Initial version.
 */
@isTest
private class TransactionJournalSelectorTest {

    @isTest
    static void testSelectByReservationIds_ReturnsJournalsForGivenReservations() {
        TriggerActivation.getInstance().isRunTrigger = false;
        // TransactionJournal requires a member ("Select a loyalty program member")
        Account memberAccount = new Account(FirstName = 'Tj', LastName = 'Selector', PersonEmail = 'tj.selector@example.com');
        insert memberAccount;
        memberAccount = [SELECT Id, PersonContactId FROM Account WHERE Id = :memberAccount.Id];
        LoyaltyProgram program = new LoyaltyProgram(Name = LoyaltyMembershipSelector.WITH_BANYAN);
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id, ContactId = memberAccount.PersonContactId,
            MembershipNumber = 'WB26TJSEL1', EnrollmentDate = Date.today(), MemberStatus = 'Active'
        );
        insert member;

        Reservation__c withJournal = new Reservation__c(combinedKey__c = 'TJSEL-001');
        Reservation__c without = new Reservation__c(combinedKey__c = 'TJSEL-002');
        insert new List<Reservation__c>{withJournal, without};
        insert new TransactionJournal(Reservation__c = withJournal.Id, MemberId = member.Id, LoyaltyProgramId = program.Id, ActivityDate = System.now());

        Test.startTest();
        List<TransactionJournal> found = TransactionJournalSelector.selectByReservationIds(new Set<Id>{withJournal.Id, without.Id});
        Test.stopTest();

        Assert.areEqual(1, found.size(), 'Only the journaled reservation is returned');
        Assert.areEqual(withJournal.Id, found[0].Reservation__c, 'Journal is linked to the expected reservation');
    }

    @isTest
    static void testSelectByReservationIds_NullAndEmptyInputsReturnEmpty() {
        Test.startTest();
        List<TransactionJournal> forNull = TransactionJournalSelector.selectByReservationIds(null);
        List<TransactionJournal> forEmpty = TransactionJournalSelector.selectByReservationIds(new Set<Id>());
        List<TransactionJournal> forNullMember = TransactionJournalSelector.selectByReservationIds(new Set<Id>{null});
        Test.stopTest();

        Assert.areEqual(0, forNull.size(), 'Null input returns an empty list');
        Assert.areEqual(0, forEmpty.size(), 'Empty input returns an empty list');
        Assert.areEqual(0, forNullMember.size(), 'A set holding only null must not query and returns an empty list');
    }
}
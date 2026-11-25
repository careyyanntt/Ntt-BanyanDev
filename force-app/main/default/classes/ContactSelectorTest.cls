/**
 * Test class for ContactSelector.
 *
 * Coverage Areas:
 * - Singleton getInstance/setInstance pattern
 * - selectContactsByEmails against real Person Account Contacts
 * - selectSuppressionByEmails against Email_Validation_Supp__c
 * - selectContactsByIds against real Person Account Contacts
 * - Null/empty input handling
 *
 * History:
 * 2026-08-13: DigitalAlchemy
 * Initial version.
 *
 * 2026-08-13: DigitalAlchemy
 * Removed selectContactsForEmailQualityBackfill coverage — that method was dropped along with
 * the one-time backfill batch (scope narrowed to forward-facing only per BG).
 *
 * 2026-08-13: DigitalAlchemy
 * Added selectContactsByIds coverage — needed to read the standard Contact.IsEmailBounced field
 * back via PersonContactId, since it has no __pc mirror on Account.
 *
 */
@isTest
private class ContactSelectorTest {

    @TestSetup
    static void setupTestData() {
        TestDataFactory.createPersonAccounts(2, true);
    }

    @isTest
    static void shouldReturnSingletonInstance() {
        Test.startTest();
        ContactSelector.IContactSelector instance1 = ContactSelector.getInstance();
        ContactSelector.IContactSelector instance2 = ContactSelector.getInstance();
        Test.stopTest();

        Assert.isNotNull(instance1, 'getInstance should never return null');
        Assert.areEqual(instance1, instance2, 'getInstance should return the same instance');
    }

    @isTest
    static void shouldAllowMockInjection() {
        ContactSelector.IContactSelector mock = new MockContactSelector();

        Test.startTest();
        ContactSelector.setInstance(mock);
        ContactSelector.IContactSelector result = ContactSelector.getInstance();
        Test.stopTest();

        Assert.areEqual(mock, result, 'setInstance should allow mock injection');
    }

    @isTest
    static void shouldReturnEmptyList_WhenEmailsNullOrEmpty() {
        Test.startTest();
        List<Contact> resultNull = ContactSelector.selectContactsByEmails(null);
        List<Contact> resultEmpty = ContactSelector.selectContactsByEmails(new Set<String>());
        Test.stopTest();

        Assert.isTrue(resultNull.isEmpty(), 'Null email set should return an empty list');
        Assert.isTrue(resultEmpty.isEmpty(), 'Empty email set should return an empty list');
    }

    @isTest
    static void shouldReturnMatchingContacts_ByEmail() {
        Contact existing = [SELECT Id, Email FROM Contact WHERE Email = 'test0@example.com' LIMIT 1];

        Test.startTest();
        List<Contact> results = ContactSelector.selectContactsByEmails(new Set<String>{'test0@example.com'});
        Test.stopTest();

        Assert.areEqual(1, results.size(), 'Should return the one Contact matching this email');
        Assert.areEqual(existing.Id, results[0].Id, 'Should return the matching Contact record');
    }

    @isTest
    static void shouldReturnEmptyList_WhenSuppressionEmailsNullOrEmpty() {
        Test.startTest();
        List<Email_Validation_Supp__c> resultNull = ContactSelector.selectSuppressionByEmails(null);
        List<Email_Validation_Supp__c> resultEmpty = ContactSelector.selectSuppressionByEmails(new Set<String>());
        Test.stopTest();

        Assert.isTrue(resultNull.isEmpty(), 'Null email set should return an empty list');
        Assert.isTrue(resultEmpty.isEmpty(), 'Empty email set should return an empty list');
    }

    @isTest
    static void shouldReturnMatchingSuppressionRow_ByEmail() {
        insert new Email_Validation_Supp__c(Name = 'Cendyn-1', email__c = 'suppressed@example.com', suppyn__c = true);

        Test.startTest();
        List<Email_Validation_Supp__c> results = ContactSelector.selectSuppressionByEmails(
            new Set<String>{'suppressed@example.com'}
        );
        Test.stopTest();

        Assert.areEqual(1, results.size(), 'Should return the one suppression row matching this email');
        Assert.isTrue(results[0].suppyn__c, 'suppyn__c should be true on the returned row');
    }

    @isTest
    static void shouldReturnEmptyList_WhenContactIdsNullOrEmpty() {
        Test.startTest();
        List<Contact> resultNull = ContactSelector.selectContactsByIds(null);
        List<Contact> resultEmpty = ContactSelector.selectContactsByIds(new Set<Id>());
        Test.stopTest();

        Assert.isTrue(resultNull.isEmpty(), 'Null Id set should return an empty list');
        Assert.isTrue(resultEmpty.isEmpty(), 'Empty Id set should return an empty list');
    }

    @isTest
    static void shouldReturnMatchingContacts_ById() {
        Contact existing = [SELECT Id, IsEmailBounced FROM Contact WHERE Email = 'test0@example.com' LIMIT 1];

        Test.startTest();
        List<Contact> results = ContactSelector.selectContactsByIds(new Set<Id>{existing.Id});
        Test.stopTest();

        Assert.areEqual(1, results.size(), 'Should return the one Contact matching this Id');
        Assert.areEqual(existing.Id, results[0].Id, 'Should return the matching Contact record');
    }

    // ─── Test Mocks ──────────────────────────────────────────────────────────

    private class MockContactSelector implements ContactSelector.IContactSelector {
        public List<Contact> selectContactsByEmails(Set<String> emails) { return new List<Contact>(); }
        public List<Email_Validation_Supp__c> selectSuppressionByEmails(Set<String> emails) { return new List<Email_Validation_Supp__c>(); }
        public List<Contact> selectContactsByIds(Set<Id> contactIds) { return new List<Contact>(); }
    }
}
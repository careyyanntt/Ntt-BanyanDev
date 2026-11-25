/**
 * Test class for ContactEmailQualityService.
 *
 * Coverage Areas:
 * - IsOTAAddress__pc via real BlackList__c (Category__c = 'Email Domain') data
 * - EmailSuppressed__pc via mocked ContactSelector (Email_Validation_Supp__c match)
 * - Duplicate_Flag__pc via mocked ContactSelector: self-exclusion on update, latest-created
 *   record survives among two pre-existing duplicates, list-position tiebreak (last wins)
 *   between two brand-new inserts sharing an email in the same batch, and demotion of an
 *   existing Contact sibling (real DML, not just an in-memory field) when a new Account outranks it
 * - Sync_To_MC__pc compound gate — each individual exclusion criterion, including the standard
 *   Contact.IsEmailBounced check (read back via PersonContactId, mocked selectContactsByIds)
 * - Null/empty/blank-email handling
 * - Bulk safety (query count stays constant regardless of list size)
 *
 * History:
 * 2026-08-13: DigitalAlchemy
 * Initial version (Contact-based).
 *
 * 2026-08-13: DigitalAlchemy
 * Rebuilt against the Account-based rewrite of ContactEmailQualityService — ContactTrigger
 * never fires for Person Account Contacts in this org, so the service now operates on Account
 * and writes the __pc mirror fields; this test evaluates List<Account> instead of List<Contact>.
 *
 * 2026-08-13: DigitalAlchemy
 * Bounce test rebuilt against the standard Contact.IsEmailBounced field (no __pc mirror exists,
 * so it's read back via PersonContactId) instead of the custom IsEmailBounced__pc; added the
 * suppyn__c=false-equivalent negative case (shouldNotExcludeFromSync_WhenIsEmailBouncedFalse) and
 * bumped the bulk-safety query budget from 3 to 4 for the new selectContactsByIds call.
 *
 */
@isTest
private class ContactEmailQualityServiceTest {

    @TestSetup
    static void setupTestData() {
        TestDataFactory.createBlackListRecords('Email Domain', new List<String>{'booking.com'}, true);
    }

    @isTest
    static void shouldEvaluateCleanAccount_AsSyncEligible() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'clean@example.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.IsOTAAddress__pc, 'Clean domain should not be flagged as OTA');
        Assert.isFalse(thisAccount.EmailSuppressed__pc, 'No suppression match should leave EmailSuppressed__pc false');
        Assert.isFalse(thisAccount.Duplicate_Flag__pc, 'No other Contact with this email should leave Duplicate_Flag__pc false');
        Assert.isTrue(thisAccount.Sync_To_MC__pc, 'A clean Account should remain sync-eligible');
    }

    @isTest
    static void shouldFlagOTAAddress_AndExcludeFromSync() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'guest@booking.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isTrue(thisAccount.IsOTAAddress__pc, 'booking.com is a BlackList__c Email Domain entry');
        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'OTA address should exclude the Account from MC sync');
    }

    @isTest
    static void shouldFlagEmailSuppressed_AndExcludeFromSync() {
        MockContactSelector mock = new MockContactSelector();
        mock.suppressionToReturn = new List<Email_Validation_Supp__c>{
            new Email_Validation_Supp__c(email__c = 'suppressed@example.com', suppyn__c = true)
        };
        ContactSelector.setInstance(mock);
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'Suppressed@Example.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isTrue(thisAccount.EmailSuppressed__pc, 'Case-insensitive match against Email_Validation_Supp__c should flag suppression');
        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Suppressed email should exclude the Account from MC sync');
    }

    @isTest
    static void shouldNotFlagEmailSuppressed_WhenSuppynFalse() {
        MockContactSelector mock = new MockContactSelector();
        mock.suppressionToReturn = new List<Email_Validation_Supp__c>{
            new Email_Validation_Supp__c(email__c = 'notsuppressed@example.com', suppyn__c = false)
        };
        ContactSelector.setInstance(mock);
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'notsuppressed@example.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.EmailSuppressed__pc, 'suppyn__c = false should not flag EmailSuppressed__pc');
        Assert.isTrue(thisAccount.Sync_To_MC__pc, 'Should remain sync-eligible when suppyn__c is false');
    }

    @isTest
    static void shouldSurviveAndDemoteExistingSibling_WhenNewAccountSharesEmail() {
        List<Account> people = TestDataFactory.createPersonAccounts(1, true);
        Contact otherExisting = [SELECT Id, Email FROM Contact WHERE AccountId = :people[0].Id LIMIT 1];

        MockContactSelector mock = new MockContactSelector();
        mock.contactsToReturn = new List<Contact>{
            new Contact(Id = otherExisting.Id, Email = 'shared@example.com')
        };
        ContactSelector.setInstance(mock);
        Account newAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'shared@example.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{newAccount});
        ContactEmailQualityService.demoteSupersededSiblings(new List<Account>{newAccount});
        Test.stopTest();

        Assert.isFalse(newAccount.Duplicate_Flag__pc, 'A brand-new Account is always the most recent, so it survives as non-duplicate');
        Assert.isTrue(newAccount.Sync_To_MC__pc, 'The surviving new Account should remain sync-eligible');

        Contact demoted = [SELECT Duplicate_Flag__c, Sync_To_MC__c FROM Contact WHERE Id = :otherExisting.Id];
        Assert.isTrue(demoted.Duplicate_Flag__c, 'The existing sibling is outside Trigger.new, so it needs its own DML update once a newer duplicate supersedes it');
        Assert.isFalse(demoted.Sync_To_MC__c, 'The demoted sibling should be excluded from MC sync');
    }

    @isTest
    static void shouldNotFlagDuplicate_WhenOnlyMatchIsSelf() {
        List<Account> people = TestDataFactory.createPersonAccounts(1, true);
        Account self = [SELECT Id, PersonContactId, PersonEmail, CreatedDate, PersonHasOptedOutOfEmail, IsEmailBounced__pc, IsEmailHeld__pc, IsEmailHardBounced__pc FROM Account WHERE Id = :people[0].Id LIMIT 1];

        MockContactSelector mock = new MockContactSelector();
        mock.contactsToReturn = new List<Contact>{
            new Contact(Id = self.PersonContactId, Email = self.PersonEmail)
        };
        ContactSelector.setInstance(mock);
        // PersonContactId isn't writeable via constructor, so reuse the queried "self" record
        // directly — it already carries Id/PersonContactId/PersonEmail, simulating the
        // update-path record for the same Account where the only "existing" match is itself.

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{self});
        Test.stopTest();

        Assert.isFalse(self.Duplicate_Flag__pc, 'An Account should never be flagged as a duplicate of itself');
    }

    @isTest
    static void shouldFlagOnlyTheEarlierAccount_WhenTwoExistingContactsShareEmail() {
        // Two already-existing Accounts sharing an email — the later-created one survives, the
        // earlier one is flagged. Uses two separate real inserts rather than Test.setCreatedDate,
        // since setCreatedDate does not work on a Person-Account-implicit Contact in this org
        // ("isn't part of this transaction") — natural sequential inserts give a genuinely later
        // real CreatedDate without needing to force it.
        List<Account> earlyPeople = TestDataFactory.createPersonAccounts(1, true, new Map<String, Object>{'PersonEmail' => 'dup@example.com'});
        List<Account> latePeople  = TestDataFactory.createPersonAccounts(1, true, new Map<String, Object>{'PersonEmail' => 'dup@example.com'});

        Account earlyContact = [SELECT Id, PersonContactId, PersonEmail, CreatedDate, PersonHasOptedOutOfEmail, IsEmailBounced__pc, IsEmailHeld__pc, IsEmailHardBounced__pc FROM Account WHERE Id = :earlyPeople[0].Id LIMIT 1];
        Account lateContact  = [SELECT Id, PersonContactId, PersonEmail, CreatedDate, PersonHasOptedOutOfEmail, IsEmailBounced__pc, IsEmailHeld__pc, IsEmailHardBounced__pc FROM Account WHERE Id = :latePeople[0].Id LIMIT 1];

        MockContactSelector mock = new MockContactSelector();
        mock.contactsToReturn = [SELECT Id, Email, CreatedDate FROM Contact WHERE Id IN (:earlyContact.PersonContactId, :lateContact.PersonContactId)];
        ContactSelector.setInstance(mock);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{earlyContact, lateContact});
        Test.stopTest();

        Assert.isTrue(earlyContact.Duplicate_Flag__pc, 'The earlier-created Account should be flagged as the duplicate');
        Assert.isFalse(lateContact.Duplicate_Flag__pc, 'The later-created Account should survive as non-duplicate');
        Assert.isFalse(earlyContact.Sync_To_MC__pc, 'The flagged duplicate should be excluded from MC sync');
        Assert.isTrue(lateContact.Sync_To_MC__pc, 'The surviving Account should remain sync-eligible');
    }

    @isTest
    static void shouldFlagOnlyTheFirstNewAccount_WhenTwoInsertsShareEmailInTheSameBatch() {
        // Two brand-new Accounts (no Id, no CreatedDate) sharing an email within the same
        // insert — no existing DB record for either, so list position is the only available
        // tiebreaker, and the last one in the batch wins.
        ContactSelector.setInstance(new MockContactSelector());
        Account firstInBatch  = new Account(FirstName = 'First', LastName = 'Doe', PersonEmail = 'newdup@example.com');
        Account secondInBatch = new Account(FirstName = 'Second', LastName = 'Doe', PersonEmail = 'newdup@example.com');

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{firstInBatch, secondInBatch});
        Test.stopTest();

        Assert.isTrue(firstInBatch.Duplicate_Flag__pc, 'The first record in the batch should be flagged, since the later one in the same batch outranks it');
        Assert.isFalse(secondInBatch.Duplicate_Flag__pc, 'The last record in the batch sharing this email should survive as non-duplicate');
    }

    @isTest
    static void shouldExcludeFromSync_WhenHasOptedOutOfEmail() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'clean@example.com', PersonHasOptedOutOfEmail = true);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Opted-out Account should be excluded from MC sync');
    }

    @isTest
    static void shouldExcludeFromSync_WhenIsEmailBounced() {
        // The standard IsEmailBounced checkbox has no __pc mirror on Account, so this reads back
        // through Contact via PersonContactId — needs a real Person Account for a real Id to key on.
        List<Account> people = TestDataFactory.createPersonAccounts(1, true, new Map<String, Object>{'PersonEmail' => 'bounced@example.com'});
        Account thisAccount = [SELECT Id, PersonContactId, PersonEmail, CreatedDate, PersonHasOptedOutOfEmail, IsEmailHeld__pc, IsEmailHardBounced__pc FROM Account WHERE Id = :people[0].Id LIMIT 1];

        // IsEmailBounced is a genuinely non-editable platform field — rejected by both the
        // constructor (compile error) and put() (runtime SObjectException). JSON.deserialize is
        // the standard workaround for populating a read-only field on an in-memory test object.
        Contact bouncedContact = (Contact) JSON.deserialize(
            '{"Id":"' + thisAccount.PersonContactId + '","IsEmailBounced":true}', Contact.class
        );
        MockContactSelector mock = new MockContactSelector();
        mock.contactsByIdToReturn = new List<Contact>{ bouncedContact };
        ContactSelector.setInstance(mock);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Bounced Account should be excluded from MC sync');
    }

    @isTest
    static void shouldNotExcludeFromSync_WhenIsEmailBouncedFalse() {
        List<Account> people = TestDataFactory.createPersonAccounts(1, true, new Map<String, Object>{'PersonEmail' => 'notbounced@example.com'});
        Account thisAccount = [SELECT Id, PersonContactId, PersonEmail, CreatedDate, PersonHasOptedOutOfEmail, IsEmailHeld__pc, IsEmailHardBounced__pc FROM Account WHERE Id = :people[0].Id LIMIT 1];

        // IsEmailBounced defaults to null/false on an in-memory Contact — no need to force it.
        Contact notBouncedContact = new Contact(Id = thisAccount.PersonContactId);
        MockContactSelector mock = new MockContactSelector();
        mock.contactsByIdToReturn = new List<Contact>{ notBouncedContact };
        ContactSelector.setInstance(mock);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isTrue(thisAccount.Sync_To_MC__pc, 'Non-bounced Account should remain sync-eligible');
    }

    @isTest
    static void shouldExcludeFromSync_WhenIsEmailHeld() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'clean@example.com', IsEmailHeld__pc = true);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Held Account should be excluded from MC sync');
    }

    @isTest
    static void shouldExcludeFromSync_WhenIsEmailHardBounced() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = 'clean@example.com', IsEmailHardBounced__pc = true);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Hard-bounced Account should be excluded from MC sync');
    }

    @isTest
    static void shouldExcludeFromSync_WhenEmailBlank() {
        ContactSelector.setInstance(new MockContactSelector());
        Account thisAccount = new Account(FirstName = 'John', LastName = 'Doe', PersonEmail = null);

        Test.startTest();
        ContactEmailQualityService.evaluate(new List<Account>{thisAccount});
        Test.stopTest();

        Assert.isFalse(thisAccount.IsOTAAddress__pc, 'Blank email cannot be an OTA domain');
        Assert.isFalse(thisAccount.Duplicate_Flag__pc, 'Blank email cannot be a duplicate');
        Assert.isFalse(thisAccount.EmailSuppressed__pc, 'Blank email cannot match a suppression row');
        Assert.isFalse(thisAccount.Sync_To_MC__pc, 'Blank email should be excluded from MC sync');
    }

    @isTest
    static void shouldNoOp_WhenAccountListNullOrEmpty() {
        Test.startTest();
        ContactEmailQualityService.evaluate(null);
        ContactEmailQualityService.evaluate(new List<Account>());
        Test.stopTest();
        // No exception thrown is the assertion here.
        Assert.isTrue(true, 'evaluate should no-op safely on null/empty input');
    }

    @isTest
    static void shouldStayBulkSafe_AcrossManyRecords() {
        ContactSelector.setInstance(new MockContactSelector());
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            accounts.add(new Account(FirstName = 'Bulk', LastName = 'Test' + i, PersonEmail = 'bulk' + i + '@example.com'));
        }

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        ContactEmailQualityService.evaluate(accounts);
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Test.stopTest();

        Assert.isTrue(queriesUsed <= 4, 'evaluate should issue at most 4 queries regardless of list size, got ' + queriesUsed);
        for (Account thisAccount : accounts) {
            Assert.isTrue(thisAccount.Sync_To_MC__pc, 'Every clean bulk record should remain sync-eligible');
        }
    }

    // ─── Test Mocks ──────────────────────────────────────────────────────────

    private class MockContactSelector implements ContactSelector.IContactSelector {
        public List<Contact> contactsToReturn = new List<Contact>();
        public List<Email_Validation_Supp__c> suppressionToReturn = new List<Email_Validation_Supp__c>();
        public List<Contact> contactsByIdToReturn = new List<Contact>();

        public List<Contact> selectContactsByEmails(Set<String> emails) { return this.contactsToReturn; }
        public List<Email_Validation_Supp__c> selectSuppressionByEmails(Set<String> emails) { return this.suppressionToReturn; }
        public List<Contact> selectContactsByIds(Set<Id> contactIds) { return this.contactsByIdToReturn; }
    }
}
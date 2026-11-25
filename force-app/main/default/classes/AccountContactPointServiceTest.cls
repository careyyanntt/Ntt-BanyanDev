/**
 * AccountContactPointServiceTest
 *
 * Purpose:
 *   Unit tests for AccountContactPointService covering email and phone contact
 *   point processing. Exercises the service's batching, validation, normalization,
 *   insert/update retry behavior, and handling of null/empty inputs.
 *
 * Coverage:
 * - processEmails: validation (EmailFormattedResult), normalization (EmailFormatted__c),
 *   insertion, update-retry logic, handling null/empty lists, and bulk processing.
 * - processPhones: validation (PhoneNumberFormattedResult), normalization (PhoneNumberFormatted__c),
 *   insertion, update-retry logic, handling null/empty lists, and bulk processing.
 *
 * Notes:
 * - Tests use TestDataFactory to create person accounts for bulk scenarios.
 * 
 * History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version.
 * 
 */
@IsTest
private class AccountContactPointServiceTest {

    // ─── Test Setup ──────────────────────────────────────────────────────

    @TestSetup
    static void setupTestData() {
        List<Account> accounts = TestDataFactory.createPersonAccounts(251, true);
    }

    private static AccountListener.AccountRequest makeRequest(Account acct) {
        AccountListener.AccountRequest req = new AccountListener.AccountRequest();
        req.customer = acct;
        req.emails = new List<ContactPointEmail>();
        req.phones = new List<ContactPointPhone>();
        req.addresses = new List<AccountListener.AddressInfo>();
        return req;
    }

    // ─── Email Processing Tests ──────────────────────────────────────────

    /** Verify processing and insertion of multiple ContactPointEmail records. */
    @IsTest
    static void shouldProcessEmails_WhenValidInputProvided() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails.addAll(buildTestEmails(accountId, 3));

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointEmail> inserted = [
            SELECT Id, EmailAddress, EmailFormatted__c, UniqueKey__c, ParentId 
            FROM ContactPointEmail 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(3, inserted.size(), 'Should insert 3 email contact points');
        Assert.areEqual(3, result.size(), 'Should return 3 processed emails');
        Assert.areEqual(accountId, inserted[0].ParentId, 'ParentId should match account');
        Assert.isTrue(
            inserted[0].UniqueKey__c.startsWith(accountId), 
            'UniqueKey should start with accountId'
        );
    }

    /** Return empty list when accountId is null for emails. */
    @IsTest
    static void shouldReturnEmpty_WhenNullAccountId() {
        // Given
        AccountListener.AccountRequest req = makeRequest(null);
        req.emails.addAll(buildTestEmails(null, 1));

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            null, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for null accountId');
    }

    /** Return empty list when emails parameter is null. */
    @IsTest
    static void shouldReturnEmpty_WhenNullEmailList() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails = null;

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accounts[0].Id, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for null email list');
    }

    /** Return empty list when emails parameter is empty. */
    @IsTest
    static void shouldReturnEmpty_WhenEmptyEmailList() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        AccountListener.AccountRequest req = makeRequest(accounts[0]);

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accounts[0].Id, 
            req,
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for empty email list');
    }

    /** Skip emails with invalid EmailFormattedResult and insert only valid ones. */
    @IsTest
    static void shouldSkipInvalidEmails_WhenEmailFormattedResultIsInvalid() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<ContactPointEmail> emails = new List<ContactPointEmail>{
            new ContactPointEmail(
                EmailAddress = 'invalid@test.com',
                EmailFormatted__c = 'invalid@test.com',
                EmailFormattedResult__c = 'Invalid'
            ),
            new ContactPointEmail(
                EmailAddress = 'valid@test.com',
                EmailFormatted__c = 'valid@test.com',
                EmailFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails = emails;

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointEmail> inserted = [
            SELECT Id, EmailAddress 
            FROM ContactPointEmail 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert only valid email');
        Assert.areEqual(1, result.size(), 'Should return only valid email');
        Assert.areEqual('valid@test.com', inserted[0].EmailAddress, 'Should insert valid email');
    }

    /** Normalize stored EmailAddress to EmailFormatted__c when they differ. */
    @IsTest
    static void shouldUpdateEmailAddress_WhenFormattedDiffers() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<ContactPointEmail> emails = new List<ContactPointEmail>{
            new ContactPointEmail(
                EmailAddress = 'Original_01@Test.COM',
                EmailFormatted__c = 'original@test.com',
                EmailFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails = emails;

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointEmail> inserted = [
            SELECT Id, EmailAddress 
            FROM ContactPointEmail 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert 1 email');
        Assert.areEqual('original@test.com', inserted[0].EmailAddress, 
            'EmailAddress should be updated to formatted value');
    }

    /** Process large bulk email lists (251 records) to validate batching. */
    @IsTest
    static void shouldProcessBulkEmails_WhenMultipleRecords() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account];
        Id accountId = accounts[0].Id;
        List<ContactPointEmail> emails = buildTestEmails(accountId, 251);

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails = emails;

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointEmail> inserted = [
            SELECT Id 
            FROM ContactPointEmail 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(251, inserted.size(), 'Should insert 251 email contact points');
        Assert.areEqual(251, result.size(), 'Should return 251 processed emails');
    }

    /** Retry update on existing ContactPointEmail when isNew is false. */
    @IsTest
    static void shouldRetryUpdate_WhenExistingRecordAndNotNew() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        
        // Create initial email
        ContactPointEmail initialEmail = new ContactPointEmail(
            ParentId = accountId,
            EmailAddress = 'test@example.com',
            EmailFormatted__c = 'test@example.com',
            UniqueKey__c = accountId + '-test@example.com'
        );
        insert initialEmail;

        // Create same email for update
        List<ContactPointEmail> emails = new List<ContactPointEmail>{
            new ContactPointEmail(
                EmailAddress = 'test@example.com',
                EmailFormatted__c = 'test@example.com',
                EmailFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.emails = emails;

        // When
        Test.startTest();
        List<ContactPointEmail> result = AccountContactPointService.processEmails(
            accountId, 
            req, 
            false // Not a new record
        );
        Test.stopTest();

        // Then
        List<ContactPointEmail> updated = [
            SELECT Id, EmailAddress 
            FROM ContactPointEmail 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, updated.size(), 'Should have 1 email record');
        Assert.areEqual(1, result.size(), 'Should return 1 processed email');
    }

    // ─── Phone Processing Tests ──────────────────────────────────────────

    /** Verify processing and insertion of multiple ContactPointPhone records. */
    @IsTest
    static void shouldProcessPhones_WhenValidInputProvided() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<ContactPointPhone> phones = buildTestPhones(accountId, 3);
        
         AccountListener.AccountRequest req = makeRequest(accounts[0]);
         req.phones = phones;
        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointPhone> inserted = [
            SELECT Id, TelephoneNumber, PhoneNumberFormatted__c, UniqueKey__c, ParentId 
            FROM ContactPointPhone 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(3, inserted.size(), 'Should insert 3 phone contact points');
        Assert.areEqual(3, result.size(), 'Should return 3 processed phones');
        Assert.areEqual(accountId, inserted[0].ParentId, 'ParentId should match account');
        Assert.isTrue(
            inserted[0].UniqueKey__c.startsWith(accountId), 
            'UniqueKey should start with accountId'
        );
    }

    /** Return empty list when accountId is null for phones. */
    @IsTest
    static void shouldReturnEmpty_WhenNullAccountIdForPhones() {
        // Given
        AccountListener.AccountRequest req = makeRequest(null);
        req.phones = buildTestPhones(null, 1);

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            null, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for null accountId');
    }

    /** Return empty list when phones parameter is null. */
    @IsTest
    static void shouldReturnEmpty_WhenNullPhoneList() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.phones = null;

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accounts[0].Id, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for null phone list');
    }

    /** Return empty list when phones parameter is empty. */
    @IsTest
    static void shouldReturnEmpty_WhenEmptyPhoneList() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accounts[0].Id, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, result.size(), 'Should return empty list for empty phone list');
    }

    /** Skip phones with invalid PhoneNumberFormattedResult and insert only valid ones. */
    @IsTest
    static void shouldSkipInvalidPhones_WhenPhoneFormattedResultIsInvalid() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<ContactPointPhone> phones = new List<ContactPointPhone>{
            new ContactPointPhone(
                TelephoneNumber = '123',
                PhoneNumberFormatted__c = '123',
                PhoneNumberFormattedResult__c = 'Invalid'
            ),
            new ContactPointPhone(
                TelephoneNumber = '+1234567890',
                PhoneNumberFormatted__c = '+1234567890',
                PhoneNumberFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.phones = phones;

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointPhone> inserted = [
            SELECT Id, TelephoneNumber 
            FROM ContactPointPhone 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert only valid phone');
        Assert.areEqual(1, result.size(), 'Should return only valid phone');
        Assert.areEqual('+1234567890', inserted[0].TelephoneNumber, 'Should insert valid phone');
    }

    /** Normalize stored TelephoneNumber to PhoneNumberFormatted__c when they differ. */
    @IsTest
    static void shouldUpdatePhoneNumber_WhenFormattedDiffers() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<ContactPointPhone> phones = new List<ContactPointPhone>{
            new ContactPointPhone(
                TelephoneNumber = '1234567890',
                PhoneNumberFormatted__c = '+1234567890',
                PhoneNumberFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.phones = phones;

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointPhone> inserted = [
            SELECT Id, TelephoneNumber 
            FROM ContactPointPhone 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert 1 phone');
        Assert.areEqual('+1234567890', inserted[0].TelephoneNumber, 
            'TelephoneNumber should be updated to formatted value');
    }

    /** Process large bulk phone lists (251 records) to validate batching. */
    @IsTest
    static void shouldProcessBulkPhones_WhenMultipleRecords() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account];
        Id accountId = accounts[0].Id;
        List<ContactPointPhone> phones = buildTestPhones(accountId, 251);

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.phones = phones;

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accountId, 
            req, 
            true
        );
        Test.stopTest();

        // Then
        List<ContactPointPhone> inserted = [
            SELECT Id 
            FROM ContactPointPhone 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(251, inserted.size(), 'Should insert 251 phone contact points');
        Assert.areEqual(251, result.size(), 'Should return 251 processed phones');
    }

    /** Retry update on existing ContactPointPhone when isNew is false. */
    @IsTest
    static void shouldRetryUpdate_WhenExistingPhoneAndNotNew() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        
        // Create initial phone
        ContactPointPhone initialPhone = new ContactPointPhone(
            ParentId = accountId,
            TelephoneNumber = '+1234567890',
            PhoneNumberFormatted__c = '+1234567890',
            UniqueKey__c = accountId + '-+1234567890'
        );
        insert initialPhone;

        // Create same phone for update
        List<ContactPointPhone> phones = new List<ContactPointPhone>{
            new ContactPointPhone(
                TelephoneNumber = '+1234567890',
                PhoneNumberFormatted__c = '+1234567890',
                PhoneNumberFormattedResult__c = 'Valid'
            )
        };

        AccountListener.AccountRequest req = makeRequest(accounts[0]);
        req.phones = phones;

        // When
        Test.startTest();
        List<ContactPointPhone> result = AccountContactPointService.processPhones(
            accountId, 
            req, 
            false // Not a new record
        );
        Test.stopTest();

        // Then
        List<ContactPointPhone> updated = [
            SELECT Id, TelephoneNumber 
            FROM ContactPointPhone 
            WHERE ParentId = :accountId
        ];
        Assert.areEqual(1, updated.size(), 'Should have 1 phone record');
        Assert.areEqual(1, result.size(), 'Should return 1 processed phone');
    }

    // ─── Helper Methods ──────────────────────────────────────────────────

    /**
     * Builds test ContactPointEmail records
     */
    private static List<ContactPointEmail> buildTestEmails(Id accountId, Integer count) {
        List<ContactPointEmail> emails = new List<ContactPointEmail>();
        for (Integer i = 0; i < count; i++) {
            emails.add(new ContactPointEmail(
                EmailAddress = 'test' + i + '@example.com',
                EmailFormatted__c = 'test' + i + '@example.com',
                EmailFormattedResult__c = 'Valid'
            ));
        }
        return emails;
    }

    /**
     * Builds test ContactPointPhone records
     */
    private static List<ContactPointPhone> buildTestPhones(Id accountId, Integer count) {
        List<ContactPointPhone> phones = new List<ContactPointPhone>();
        for (Integer i = 0; i < count; i++) {
            phones.add(new ContactPointPhone(
                TelephoneNumber = '+123456789' + i,
                PhoneNumberFormatted__c = '+123456789' + i,
                PhoneNumberFormattedResult__c = 'Valid'
            ));
        }
        return phones;
    }
}
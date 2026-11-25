/**
 * Test class for AccountBlacklistValidator
 * 
 * Coverage Areas:
 * - Blacklisted email validation (OTA and explicit blacklist)
 * - Blacklisted phone validation (invalid length and explicit blacklist)
 * - ContactPoint tagging for blacklisted data
 * - Null and empty input handling
 * 
 *  History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version.
 */
@isTest
private class AccountBlacklistValidatorTest {

    // ─── Test Setup ──────────────────────────────────────────────────────

    @TestSetup
    static void setupTestData() {
        // No persistent data needed - tests use mock data
        List<BlackList__c> blacklistEntries = new List<BlackList__c>{
            new BlackList__c(Category__c = 'Email Domain', Value__c = 'booking.com'),
            new BlackList__c(Category__c = 'Email', Value__c = 'blacklisted@test.com'),
            new BlackList__c(Category__c = 'Phone', Value__c = '+15555555555')
        };
        insert blacklistEntries;
    }

    // ─── Positive Test Cases ─────────────────────────────────────────────

    /** Move OTA-domain email to Original_Email__c and tag primary email as blacklisted. */
    @isTest
    static void shouldMoveEmailToOriginal_WhenOTADomain() {
        // Given
        Account testAccount = new Account(
            FirstName = 'John',
            LastName = 'Doe',
            PersonEmail = 'test@booking.com'  // OTA domain
        );

        ContactPointEmail primaryEmail = new ContactPointEmail(
            EmailAddress = 'test@booking.com',
            isPrimary = true
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = new List<ContactPointEmail>{ primaryEmail };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('test@booking.com', result.Original_Email__c, 
            'Original email should be preserved');
        Assert.areEqual('OTA', result.Bad_Email_Reason__c, 
            'Reason should be OTA');
        Assert.isNull(result.PersonEmail, 
            'PersonEmail should be cleared');
        Assert.isTrue(primaryEmail.Is_Blacklisted__c, 
            'ContactPointEmail should be tagged as blacklisted');
    }

    /** Move explicitly blacklisted email to Original_Email__c and tag it blacklisted. */
    @isTest
    static void shouldMoveEmailToOriginal_WhenExplicitlyBlacklisted() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Jane',
            LastName = 'Smith',
            PersonEmail = 'blacklisted@test.com'
        );

        ContactPointEmail primaryEmail = new ContactPointEmail(
            EmailAddress = 'blacklisted@test.com',
            isPrimary = true
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = new List<ContactPointEmail>{ primaryEmail };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('blacklisted@test.com', result.Original_Email__c, 
            'Original email should be preserved');
        Assert.areEqual('Email is Blacklisted', result.Bad_Email_Reason__c, 
            'Reason should indicate blacklisted');
        Assert.isNull(result.PersonEmail, 
            'PersonEmail should be cleared');
        Assert.isTrue(primaryEmail.Is_Blacklisted__c, 
            'ContactPointEmail should be tagged as blacklisted');
    }

    /** Move invalid-length phone to Original_Phone__c and tag primary phone as blacklisted. */
    @isTest
    static void shouldMovePhoneToOriginal_WhenInvalidLength() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Bob',
            LastName = 'Johnson',
            PersonMobilePhone = '123'  // Too short
        );

        ContactPointPhone primaryPhone = new ContactPointPhone(
            TelephoneNumber = '123',
            isPrimary = true
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.phones = new List<ContactPointPhone>{ primaryPhone };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('123', result.Original_Phone__c, 
            'Original phone should be preserved');
        Assert.areEqual('Invalid Length', result.Bad_Phone_Reason__c, 
            'Reason should be Invalid Length');
        Assert.isNull(result.PersonMobilePhone, 
            'PersonMobilePhone should be cleared');
        Assert.isTrue(primaryPhone.Is_Blacklisted__c, 
            'ContactPointPhone should be tagged as blacklisted');
    }

    /** Move explicitly blacklisted phone to Original_Phone__c and tag it blacklisted. */
    @isTest
    static void shouldMovePhoneToOriginal_WhenExplicitlyBlacklisted() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Alice',
            LastName = 'Williams',
            PersonMobilePhone = '+15555555555'  // Valid length but blacklisted
        );

        ContactPointPhone primaryPhone = new ContactPointPhone(
            TelephoneNumber = '+15555555555',
            isPrimary = true
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.phones = new List<ContactPointPhone>{ primaryPhone };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('+15555555555', result.Original_Phone__c, 
            'Original phone should be preserved');
        Assert.areEqual('OTA', result.Bad_Phone_Reason__c, 
            'Reason should be OTA');
        Assert.isNull(result.PersonMobilePhone, 
            'PersonMobilePhone should be cleared');
        Assert.isTrue(primaryPhone.Is_Blacklisted__c, 
            'ContactPointPhone should be tagged as blacklisted');
    }

    /** Preserve valid email and phone values; do not set original/reason or tag ContactPoints. */
    @isTest
    static void shouldPreserveValidEmailAndPhone_WhenNotBlacklisted() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Valid',
            LastName = 'User',
            PersonEmail = 'valid@example.com',
            PersonMobilePhone = '+15551234567'
        );

        ContactPointEmail primaryEmail = new ContactPointEmail(
            EmailAddress = 'valid@example.com',
            isPrimary = true
        );

        ContactPointPhone primaryPhone = new ContactPointPhone(
            TelephoneNumber = '+15551234567',
            isPrimary = true
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = new List<ContactPointEmail>{ primaryEmail };
        request.phones = new List<ContactPointPhone>{ primaryPhone };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('valid@example.com', result.PersonEmail, 
            'Valid email should be preserved');
        Assert.areEqual('+15551234567', result.PersonMobilePhone, 
            'Valid phone should be preserved');
        Assert.isNull(result.Original_Email__c, 
            'Original email should not be set');
        Assert.isNull(result.Original_Phone__c, 
            'Original phone should not be set');
        Assert.isNull(result.Bad_Email_Reason__c, 
            'Bad email reason should not be set');
        Assert.isNull(result.Bad_Phone_Reason__c, 
            'Bad phone reason should not be set');
        Assert.isFalse(primaryEmail.Is_Blacklisted__c == true, 
            'Email should not be tagged as blacklisted');
        Assert.isFalse(primaryPhone.Is_Blacklisted__c == true, 
            'Phone should not be tagged as blacklisted');
    }

    // ─── Edge Case Test Cases ────────────────────────────────────────────

    /** Return null when a null Account is provided to the validator. */
    @isTest
    static void shouldHandleNullAccount_Gracefully() {
        // Given
        Account nullAccount = null;
        AccountListener.AccountRequest request = new AccountListener.AccountRequest();

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(nullAccount, request);
        Test.stopTest();

        // Then
        Assert.isNull(result, 'Null account should return null');
    }

    /** Leave blank PersonEmail unchanged and do not set Original_Email__c. */
    @isTest
    static void shouldHandleBlankEmail_WithoutError() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Blank',
            LastName = 'Email',
            PersonEmail = ''
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = new List<ContactPointEmail>();

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('', result.PersonEmail, 
            'Blank email should remain unchanged');
        Assert.isNull(result.Original_Email__c, 
            'Original email should not be set for blank value');
    }

    /** Leave blank PersonMobilePhone unchanged and do not set Original_Phone__c. */
    @isTest
    static void shouldHandleBlankPhone_WithoutError() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Blank',
            LastName = 'Phone',
            PersonMobilePhone = ''
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.phones = new List<ContactPointPhone>();

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.areEqual('', result.PersonMobilePhone, 
            'Blank phone should remain unchanged');
        Assert.isNull(result.Original_Phone__c, 
            'Original phone should not be set for blank value');
    }

    /** Process Account email even when request.emails is null; move blacklisted email to original. */
    @isTest
    static void shouldHandleNullEmailList_WithoutError() {
        // Given
        

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'test@booking.com'
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = null;

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.isNull(result.PersonEmail, 
            'Blacklisted email should still be moved even without email list');
        Assert.areEqual('test@booking.com', result.Original_Email__c, 
            'Original email should be set');
    }

    /** Process Account phone even when request.phones is null; move invalid phone to original. */
    @isTest
    static void shouldHandleNullPhoneList_WithoutError() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            PersonMobilePhone = '123'
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.phones = null;

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.isNull(result.PersonMobilePhone, 
            'Invalid phone should still be cleared even without phone list');
        Assert.areEqual('123', result.Original_Phone__c, 
            'Original phone should be set');
    }

    /** Tag only the primary ContactPointEmail as blacklisted when multiple emails provided. */
    @isTest
    static void shouldTagOnlyPrimaryEmail_WhenMultipleEmailsProvided() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Multi',
            LastName = 'Email',
            PersonEmail = 'primary@booking.com'
        );

        ContactPointEmail primaryEmail = new ContactPointEmail(
            EmailAddress = 'primary@booking.com',
            isPrimary = true
        );

        ContactPointEmail secondaryEmail = new ContactPointEmail(
            EmailAddress = 'secondary@booking.com',
            isPrimary = false
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.emails = new List<ContactPointEmail>{ primaryEmail, secondaryEmail };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.isTrue(primaryEmail.Is_Blacklisted__c, 
            'Primary email should be tagged as blacklisted');
        Assert.isFalse(secondaryEmail.Is_Blacklisted__c == true, 
            'Secondary email should not be tagged');
    }

    /** Tag only the primary ContactPointPhone as blacklisted when multiple phones provided. */
    @isTest
    static void shouldTagOnlyPrimaryPhone_WhenMultiplePhonesProvided() {
        // Given
        Account testAccount = new Account(
            FirstName = 'Multi',
            LastName = 'Phone',
            PersonMobilePhone = '123'
        );

        ContactPointPhone primaryPhone = new ContactPointPhone(
            TelephoneNumber = '123',
            isPrimary = true
        );

        ContactPointPhone secondaryPhone = new ContactPointPhone(
            TelephoneNumber = '456',
            isPrimary = false
        );

        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = testAccount;
        request.phones = new List<ContactPointPhone>{ primaryPhone, secondaryPhone };

        // When
        Test.startTest();
        Account result = AccountBlacklistValidator.checkBlacklist(testAccount, request);
        Test.stopTest();

        // Then
        Assert.isTrue(primaryPhone.Is_Blacklisted__c, 
            'Primary phone should be tagged as blacklisted');
        Assert.isFalse(secondaryPhone.Is_Blacklisted__c == true, 
            'Secondary phone should not be tagged');
    }
}
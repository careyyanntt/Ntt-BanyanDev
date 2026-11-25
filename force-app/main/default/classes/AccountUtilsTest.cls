/**
 * @description Test class for AccountUtils
 * Tests all utility methods for account-related operations including email validation,
 * blacklist checks, phone validation, and duplicate detection.
 * 
 * @author Generated via Agentforce
 * @date 2026-04-21
 */
@isTest
private class AccountUtilsTest {
    
    @TestSetup
    static void setupTestData() {
        // Create Person Accounts for duplicate email testing
        List<Account> accounts = TestDataFactory.createPersonAccounts(5, true);
        
        // Create blacklist records for various categories
        List<String> emailDomains = new List<String>{'blacklisted.com', 'spam.net', 'UPPERCASE.COM'};
        TestDataFactory.createBlackListRecords('Email Domain', emailDomains, true);
        
        List<String> emails = new List<String>{'blocked@example.com', 'spam@test.com'};
        TestDataFactory.createBlackListRecords('Email', emails, true);
        
        List<String> phones = new List<String>{'+1234567890', '+9876543210'};
        TestDataFactory.createBlackListRecords('Phone', phones, true);
    }
    
    // ============================================
    // customerEmailNullCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnTrue_WhenEmailIsNull() {
        // Given
        String email = null;
        String firstName = 'John';
        String lastName = 'Doe';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailNullCheck(email, firstName, lastName);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when email is null');
    }
    
    @isTest
    static void shouldReturnTrue_WhenEmailIsBlank() {
        // Given
        String email = '   ';
        String firstName = 'John';
        String lastName = 'Doe';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailNullCheck(email, firstName, lastName);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when email is blank');
    }
    
    @isTest
    static void shouldReturnTrue_WhenFirstNameIsNull() {
        // Given
        String email = 'test@example.com';
        String firstName = null;
        String lastName = 'Doe';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailNullCheck(email, firstName, lastName);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when firstName is null');
    }
    
    @isTest
    static void shouldReturnTrue_WhenLastNameIsBlank() {
        // Given
        String email = 'test@example.com';
        String firstName = 'John';
        String lastName = '';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailNullCheck(email, firstName, lastName);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when lastName is blank');
    }
    
    @isTest
    static void shouldReturnFalse_WhenAllFieldsAreValid() {
        // Given
        String email = 'valid@example.com';
        String firstName = 'John';
        String lastName = 'Doe';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailNullCheck(email, firstName, lastName);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when all fields are valid');
    }
    
    // ============================================
    // proxyAgencyEmailDomainCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsNull_DomainCheck() {
        // Given
        String email = null;
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is null');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsBlank_DomainCheck() {
        // Given
        String email = '   ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is blank');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailHasNoAtSymbol() {
        // Given
        String email = 'invalidemail.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email has no @ symbol');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailEndsWithAtSymbol() {
        // Given
        String email = 'test@';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email ends with @ symbol');
    }
    
    @isTest
    static void shouldReturnTrue_WhenDomainIsBlacklisted() {
        // Given
        String email = 'user@blacklisted.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when domain is blacklisted');
    }
    
    @isTest
    static void shouldReturnTrue_WhenDomainIsBlacklistedCaseInsensitive() {
        // Given
        String email = 'user@BLACKLISTED.COM';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when domain is blacklisted (case insensitive)');
    }
    
    @isTest
    static void shouldReturnTrue_WhenDomainIsBlacklistedUppercase() {
        // Given
        String email = 'user@uppercase.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when blacklist entry is uppercase');
    }
    
    @isTest
    static void shouldReturnFalse_WhenDomainIsNotBlacklisted() {
        // Given
        String email = 'user@safe-domain.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when domain is not blacklisted');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailHasSpacesAroundDomain() {
        // Given
        String email = 'user@  safe-domain.com  ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.proxyAgencyEmailDomainCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should handle spaces around domain correctly');
    }
    
    // ============================================
    // emailBlackListCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsNull_EmailCheck() {
        // Given
        String email = null;
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is null');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsBlank_EmailCheck() {
        // Given
        String email = '';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is blank');
    }
    
    @isTest
    static void shouldReturnTrue_WhenEmailIsBlacklisted() {
        // Given
        String email = 'blocked@example.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when email is blacklisted');
    }
    
    @isTest
    static void shouldReturnTrue_WhenEmailIsBlacklistedCaseInsensitive() {
        // Given
        String email = 'BLOCKED@EXAMPLE.COM';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when email is blacklisted (case insensitive)');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsNotBlacklisted() {
        // Given
        String email = 'safe@example.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is not blacklisted');
    }
    
    @isTest
    static void shouldHandleEmailWithLeadingTrailingSpaces() {
        // Given
        String email = '  blocked@example.com  ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.emailBlackListCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should handle email with leading/trailing spaces');
    }
    
    // ============================================
    // phoneBlackListCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnFalse_WhenPhoneIsNull() {
        // Given
        String phone = null;
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone is null');
    }
    
    @isTest
    static void shouldReturnFalse_WhenPhoneIsBlank() {
        // Given
        String phone = '   ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone is blank');
    }
    
    @isTest
    static void shouldReturnTrue_WhenPhoneIsBlacklisted() {
        // Given
        String phone = '+1234567890';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when phone is blacklisted');
    }
    
    @isTest
    static void shouldReturnTrue_WhenPhoneIsBlacklistedCaseInsensitive() {
        // Given
        String phone = '+9876543210';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when phone is blacklisted');
    }
    
    @isTest
    static void shouldReturnFalse_WhenPhoneIsNotBlacklisted() {
        // Given
        String phone = '+1111111111';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone is not blacklisted');
    }
    
    @isTest
    static void shouldHandlePhoneWithLeadingTrailingSpaces() {
        // Given
        String phone = '  +1234567890  ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneBlackListCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should handle phone with leading/trailing spaces');
    }
    
    // ============================================
    // phoneCharLengthCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnTrue_WhenPhoneIsNull_LengthCheck() {
        // Given
        String phone = null;
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when phone is null');
    }
    
    @isTest
    static void shouldReturnTrue_WhenPhoneTooShort() {
        // Given
        String phone = '1234567';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when phone is too short (< 8 characters)');
    }
    
    @isTest
    static void shouldReturnTrue_WhenPhoneTooLong() {
        // Given
        String phone = '12345678901234567';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when phone is too long (> 16 characters)');
    }
    
    @isTest
    static void shouldReturnFalse_WhenPhoneMinLength() {
        // Given
        String phone = '12345678';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone is exactly 8 characters');
    }
    
    @isTest
    static void shouldReturnFalse_WhenPhoneMaxLength() {
        // Given
        String phone = '1234567890123456';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone is exactly 16 characters');
    }
    
    @isTest
    static void shouldReturnFalse_WhenPhoneValidLength() {
        // Given
        String phone = '+1234567890';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when phone has valid length');
    }
    
    @isTest
    static void shouldTrimSpacesBeforeLengthCheck() {
        // Given
        String phone = '  12345678  ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.phoneCharLengthCheck(phone);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should trim spaces before checking length');
    }
    
    // ============================================
    // customerEmailDupeCheck Tests
    // ============================================
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsNull_DupeCheck() {
        // Given
        String email = null;
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailDupeCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is null');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailIsBlank_DupeCheck() {
        // Given
        String email = '   ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailDupeCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email is blank');
    }
    
    @isTest
    static void shouldReturnTrue_WhenEmailExists() {
        // Given
        String email = 'test0@example.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailDupeCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should return true when email already exists');
    }
    
    @isTest
    static void shouldReturnFalse_WhenEmailDoesNotExist() {
        // Given
        String email = 'nonexistent@example.com';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailDupeCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isFalse(result, 'Should return false when email does not exist');
    }
    
    @isTest
    static void shouldHandleEmailWithSpaces_DupeCheck() {
        // Given
        String email = '  test0@example.com  ';
        
        // When
        Test.startTest();
        Boolean result = AccountUtils.customerEmailDupeCheck(email);
        Test.stopTest();
        
        // Then
        Assert.isTrue(result, 'Should handle email with leading/trailing spaces');
    }
    
    // ============================================
    // Exception Classes Tests
    // ============================================
    
    @isTest
    static void shouldInstantiateNoPMSIdFoundException() {
        // Given/When
        Test.startTest();
        AccountUtils.NoPMSIdFoundException ex = new AccountUtils.NoPMSIdFoundException();
        AccountUtils.NoPMSIdFoundException exWithMessage = new AccountUtils.NoPMSIdFoundException('No PMS ID found');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create NoPMSIdFoundException');
        Assert.isNotNull(exWithMessage, 'Should create NoPMSIdFoundException with message');
        Assert.areEqual('No PMS ID found', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateNoContactInformationException() {
        // Given/When
        Test.startTest();
        AccountUtils.NoContactInformationException ex = new AccountUtils.NoContactInformationException();
        AccountUtils.NoContactInformationException exWithMessage = new AccountUtils.NoContactInformationException('No contact info');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create NoContactInformationException');
        Assert.isNotNull(exWithMessage, 'Should create NoContactInformationException with message');
        Assert.areEqual('No contact info', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateFoundExistMemberException() {
        // Given/When
        Test.startTest();
        AccountUtils.FoundExistMemberException ex = new AccountUtils.FoundExistMemberException();
        AccountUtils.FoundExistMemberException exWithMessage = new AccountUtils.FoundExistMemberException('Member exists');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create FoundExistMemberException');
        Assert.isNotNull(exWithMessage, 'Should create FoundExistMemberException with message');
        Assert.areEqual('Member exists', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateMissingKeyDetailsException() {
        // Given/When
        Test.startTest();
        AccountUtils.MissingKeyDetailsException ex = new AccountUtils.MissingKeyDetailsException();
        AccountUtils.MissingKeyDetailsException exWithMessage = new AccountUtils.MissingKeyDetailsException('Missing details');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create MissingKeyDetailsException');
        Assert.isNotNull(exWithMessage, 'Should create MissingKeyDetailsException with message');
        Assert.areEqual('Missing details', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateEmailVerificationException() {
        // Given/When
        Test.startTest();
        AccountUtils.EmailVerificationException ex = new AccountUtils.EmailVerificationException();
        AccountUtils.EmailVerificationException exWithMessage = new AccountUtils.EmailVerificationException('Email verification failed');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create EmailVerificationException');
        Assert.isNotNull(exWithMessage, 'Should create EmailVerificationException with message');
        Assert.areEqual('Email verification failed', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateDuplicateEmailException() {
        // Given/When
        Test.startTest();
        AccountUtils.DuplicateEmailException ex = new AccountUtils.DuplicateEmailException();
        AccountUtils.DuplicateEmailException exWithMessage = new AccountUtils.DuplicateEmailException('Duplicate email');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create DuplicateEmailException');
        Assert.isNotNull(exWithMessage, 'Should create DuplicateEmailException with message');
        Assert.areEqual('Duplicate email', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateAccountListenerException() {
        // Given/When
        Test.startTest();
        AccountUtils.AccountListenerException ex = new AccountUtils.AccountListenerException();
        AccountUtils.AccountListenerException exWithMessage = new AccountUtils.AccountListenerException('Account listener error');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create AccountListenerException');
        Assert.isNotNull(exWithMessage, 'Should create AccountListenerException with message');
        Assert.areEqual('Account listener error', exWithMessage.getMessage(), 'Exception should have correct message');
    }
    
    @isTest
    static void shouldInstantiateEnrollmentListenerException() {
        // Given/When
        Test.startTest();
        AccountUtils.EnrollmentListenerException ex = new AccountUtils.EnrollmentListenerException();
        AccountUtils.EnrollmentListenerException exWithMessage = new AccountUtils.EnrollmentListenerException('Enrollment listener error');
        Test.stopTest();
        
        // Then
        Assert.isNotNull(ex, 'Should create EnrollmentListenerException');
        Assert.isNotNull(exWithMessage, 'Should create EnrollmentListenerException with message');
        Assert.areEqual('Enrollment listener error', exWithMessage.getMessage(), 'Exception should have correct message');
    }
}
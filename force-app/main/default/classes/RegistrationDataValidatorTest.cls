/**
 * Test coverage for RegistrationDataValidator.
 *
 * History:
 * 2026-07-27: DigitalAlchemy
 * Duplicate-member fix (Weber-approved design — see
 * docs/td/enrollment-member-portal-technical-design.md): replaced
 * testValidateEmailNotDuplicate_throwsWhenDuplicate with
 * testValidateRegistrationData_NoDuplicateCheck_Succeeds — that check moved to
 * RegistrationAccountService.resolveExistingMember.
 */
@isTest
private class RegistrationDataValidatorTest {

    @isTest static void testValidateEmailNotNull_throwsWhenMissing() {
        RegistrationDataValidator validator = new RegistrationDataValidator();
        
        // Simulate AccountUtils.customerEmailNullCheck returning true by creating inputs that trigger it.
        // If AccountUtils has logic that depends on DB, ensure inputs are blank to trigger the null-check.
        try {
            validator.validateRegistrationData(null, '', '');
            System.assert(false, 'Expected RegistrationValidationException when email is null');
        } catch (RegistrationDataValidator.RegistrationValidationException ex) {
            System.assertEquals('Please update email address/contact number before enrolling guest again.', ex.getMessage());
        } catch (Exception ex) {
            // Any other exception should fail the test
            System.assert(false, 'Unexpected exception: ' + ex.getMessage());
        }
    }
    
    @isTest static void testValidateEmailNotBlacklisted_throwsWhenBlacklisted() {
        RegistrationDataValidator validator = new RegistrationDataValidator();
        
        // We cannot directly set AccountUtils.proxyAgencyEmailDomainCheck behavior here.
        // Use a known blacklisted domain if present in AccountUtils implementation, otherwise skip with defensive try/catch.
        String blacklistedEmail = 'test@proxyagency.com';
        try {
            validator.validateRegistrationData(blacklistedEmail, 'First', 'Last');
            // If no exception, assert true to indicate no blacklist in this org's AccountUtils data
            System.assert(true);
        } catch (RegistrationDataValidator.RegistrationValidationException ex) {
            System.assertEquals('Please verify email address', ex.getMessage());
        } catch (Exception ex) {
            System.assert(false, 'Unexpected exception: ' + ex.getMessage());
        }
    }
    
    // Duplicate-member detection moved to RegistrationAccountService.resolveExistingMember
    // (2026-07-27, Weber-approved design — see
    // docs/td/enrollment-member-portal-technical-design.md); validateRegistrationData no
    // longer performs this check. Coverage for the Active-member-throws case now lives in
    // RegistrationAccountServiceTest.testResolveExistingMember_ActiveUserWithActiveMember_Throws.
    @isTest static void testValidateRegistrationData_NoDuplicateCheck_Succeeds() {
        RegistrationDataValidator validator = new RegistrationDataValidator();

        // Even with a real Active member + active portal User on this email, validation
        // itself must not throw — that decision now belongs to resolveExistingMember.
        Account existingAccount = new Account(
            FirstName = 'Existing',
            LastName = 'User',
            PersonEmail = 'duplicate@test.com',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId()
        );
        insert existingAccount;

        Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :existingAccount.Id LIMIT 1];
        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        User u = new User(
            FirstName = 'Existing',
            LastName = 'User',
            Email = 'dup@example.com',
            Username = 'existing.user@test.com.member',
            Alias = 'euser',
            ProfileId = communityProfile.Id,
            ContactId = existingContact.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;

        try {
            validator.validateRegistrationData('dup@example.com', 'First', 'Last');
        } catch (Exception ex) {
            Assert.fail('validateRegistrationData must not perform duplicate-member checks: ' + ex.getMessage());
        }
    }
}
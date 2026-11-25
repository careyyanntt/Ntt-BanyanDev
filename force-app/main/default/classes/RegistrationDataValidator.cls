/**
 * @description Validates user registration data including email and blacklist checks.
 * Duplicate-member detection moved to RegistrationAccountService.resolveExistingMember
 * (2026-07-27, Weber-approved design) — it needs the guest's phone as well as email, and
 * needs to distinguish an Active member (reject) from a Pending Activation one (proceed and
 * cascade the name), which a simple validate-and-throw check can't express.
 * @author Refactored Architecture
 *
 * History:
 * 2026-07-27: DigitalAlchemy
 * Removed validateEmailNotDuplicate — see docs/td/enrollment-member-portal-technical-design.md.
 */
public without sharing class RegistrationDataValidator {

    /**
     * @description Custom exception for registration validation failures
     */
    public class RegistrationValidationException extends Exception {}

    /**
     * @description Validates all preconditions for user registration
     * @param email The email address to validate
     * @param firstName User's first name
     * @param lastName User's last name
     * @throws RegistrationValidationException if validation fails
     */
    public void validateRegistrationData(String email, String firstName, String lastName) {
        validateEmailNotNull(email, firstName, lastName);
        validateEmailNotBlacklisted(email);
    }
    
    /**
     * @description Validates that email is not null or blank
     * @param email The email address
     * @param firstName User's first name
     * @param lastName User's last name
     * @throws RegistrationValidationException if email is null/blank
     */
    @TestVisible
    private void validateEmailNotNull(String email, String firstName, String lastName) {
        if (AccountUtils.customerEmailNullCheck(email, firstName, lastName)) {
            throw new RegistrationValidationException(
                'Please update email address/contact number before enrolling guest again.'
            );
        }
    }
    
    /**
     * @description Validates that email domain is not blacklisted
     * @param email The email address
     * @throws RegistrationValidationException if email domain is blacklisted
     */
    @TestVisible
    private void validateEmailNotBlacklisted(String email) {
        if (AccountUtils.proxyAgencyEmailDomainCheck(email)) {
            throw new RegistrationValidationException('Please verify email address');
        }
    }
}
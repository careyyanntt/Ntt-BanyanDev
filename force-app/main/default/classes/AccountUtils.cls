/**
 * Description:
 * A utility class for handling account-related operations.
 * This class includes methods for validating customer emails, checking against a blacklist, and detecting duplicate emails for Person Accounts.
 * Methods:
 * - customerEmailNullCheck(String email): Checks if the email is null or blank.
 * - proxyAgencyEmailDomainCheck(String email): Checks if the email domain is blacklisted in the BlackList__c custom object under the 'Email Domain' category.
 * - customerEmailDupeCheck(String email): Checks if the email already exists for an existing Person Account by leveraging AccountSelector.selectMemberByEmail(String).
 * Note: The proxyAgencyEmailDomainCheck method performs a case-insensitive check against the blacklist and handles potential edge cases with email formatting.
 * 
 * Author: DigitalAlchemy
 * History:
 * - 2026-03-31: DigitalAlchemy
 *   Initial version.
 */
public without sharing class AccountUtils {
    /**
     * Checks if a customer email is null or blank (after trimming).
     * @param email The email string to check.
     * @return true if the email is null or blank; false otherwise.
     */
    public static Boolean customerEmailNullCheck(String email, String firstName, String lastName) {
        return String.isBlank(email) || String.isBlank(firstName) || String.isBlank(lastName);
    }

    /**
     * Checks if the email domain exists in BlackList__c where Category__c = 'Email Domain'
     * and Value__c equals the extracted domain (case-insensitive).
     * Returns true if the domain is blacklisted, false otherwise.
     * If the email is null/blank or invalid (no domain), this returns false.
     *
     * @param email The email address to check.
     * @return true if domain is blacklisted; false otherwise.
     */
    public static Boolean proxyAgencyEmailDomainCheck(String email) {
        if (String.isBlank(email)) {
            return false;
        }

        // Extract domain part after the last '@'
        String trimmed = removeExtraSpaces(email);
        Integer atIndex = trimmed.lastIndexOf('@');
        if (atIndex == -1 || atIndex == trimmed.length() - 1) {
            // No '@' or nothing after '@' - invalid for our purposes
            return false;
        }

        String domain = trimmed.substring(atIndex + 1).trim().toLowerCase();

        if (String.isBlank(domain)) {
            return false;
        }

        // Query blacklist for matching domain under 'Email Domain' category
        List<BlackList__c> bl = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Email Domain' AND Value__c = :domain
            LIMIT 1
        ];

        if (!bl.isEmpty()) {
            return true;
        }

        // If direct match failed, try case-insensitive comparison in Apex in case Value__c has case variance
        // Fetch candidates for the domain ignoring case by using LIKE (less selective) then compare in Apex
        List<BlackList__c> candidates = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Email Domain' AND Value__c LIKE :domain
            LIMIT 50
        ];
        for (BlackList__c b : candidates) {
            if (b.Value__c != null && b.Value__c.trim().toLowerCase() == domain) {
                return true;
            }
        }

        return false;
    }

    public static Boolean emailBlackListCheck(String email) {
        if (String.isBlank(email)) {
            return false;
        }
        
        // Trim email to avoid issues with leading/trailing spaces
        String trimmedEmail = removeExtraSpaces(email);

        // Query blacklist for matching email under 'Email' category
        List<BlackList__c> bl = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Email' AND Value__c = :trimmedEmail
            LIMIT 1
        ];

        if (!bl.isEmpty()) {
            return true;
        }

        // Fallback: perform case-insensitive comparison using LIKE and compare in Apex
        List<BlackList__c> candidatesPhone = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Email' AND Value__c LIKE :trimmedEmail
            LIMIT 50
        ];

        for (BlackList__c b : candidatesPhone) {
            if (b.Value__c != null && b.Value__c.trim().toLowerCase() == trimmedEmail.toLowerCase()) {
                return true;
            }
        }

        return false;
    }

    /**
     * Checks whether the provided phone exists in BlackList__c where Category__c = 'Phone'
     * Returns true if the phone is blacklisted; false otherwise.
     * If the phone is null/blank, this returns false.
     *
     * @param phone The phone string to check.
     * @return true if phone is blacklisted; false otherwise.
     */
    public static Boolean phoneBlackListCheck(String phone) {
        if (String.isBlank(phone)) {
            return false;
        }

        String trimmedPhone = removeExtraSpaces(phone);

        // Query blacklist for matching phone under 'Phone' category
        List<BlackList__c> blPhone = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Phone' AND Value__c = :trimmedPhone
            LIMIT 1
        ];

        if (!blPhone.isEmpty()) {
            return true;
        }

        // Fallback: perform case-insensitive comparison using LIKE and compare in Apex
        List<BlackList__c> candidatesPhone = [
            SELECT Id, Category__c, Value__c
            FROM BlackList__c
            WHERE Category__c = 'Phone' AND Value__c LIKE :trimmedPhone
            LIMIT 50
        ];
        for (BlackList__c b : candidatesPhone) {
            if (b.Value__c != null && b.Value__c.trim().toLowerCase() == trimmedPhone.toLowerCase()) {
                return true;
            }
        }

        return false;
    }

    /**
     * Checks whether the provided phone string length falls within acceptable bounds.
     * Returns true if the phone length is less than 8 or greater than 16.
     *
     * @param phone The phone string to validate.
     * @return true if phone length is invalid (too short <8 or too long >16); false otherwise.
     */
    public static Boolean phoneCharLengthCheck(String phone) {
        if (phone == null) {
            return true;
        }
        String trimmed = removeExtraSpaces(phone);
        Integer len = trimmed.length();
        return (len < 8 || len > 16);
    }

    /**
     * Checks if the provided email already exists for an existing Person Account (via related Contact)
     * by leveraging AccountSelector.selectMemberByEmail(String) which returns a List<Contact>.
     * Returns true if a duplicate exists (one or more contacts returned); false otherwise.
     * If the email is null/blank, returns false.
     *
     * @param email The email address to check.
     * @return true if duplicate email exists; false otherwise.
     */
    public static Boolean customerEmailDupeCheck(String email) {
        if (String.isBlank(email)) {
            return false;
        }
        String trimmed = removeExtraSpaces(email);
        // Call existing selector method that returns List<Contact> for the given email
        List<Contact> matches = AccountSelector.selectMemberByEmail(trimmed);
        return (matches != null && !matches.isEmpty());
    }

    private static String removeExtraSpaces(String input) {
        if (input == null) {
            return null;
        }
        return input.trim().deleteWhitespace();
    }

    // Custom exceptions for use in enrollment and membership detail contexts
    public class NoPMSIdFoundException extends Exception{}  // Reserved error code: 501
    public class NoContactInformationException extends Exception{}  // Reserved error code: 502
    public class FoundExistMemberException extends Exception{}  // Reserved error code: 503
    public class MissingKeyDetailsException extends Exception{}  // Reserved error code: 504 -> merged with 502
    public class EmailVerificationException extends Exception{}  // Reserved error code: 505
    public class DuplicateEmailException extends Exception{}  // Reserved error code: 506
    public class AccountListenerException extends Exception {}
    public class EnrollmentListenerException extends Exception {}
    public class CustomException extends Exception {}
}
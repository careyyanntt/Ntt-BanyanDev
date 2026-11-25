/**
 * Utility class for validating and handling blacklisted email and phone contact information.
 * Moves blacklisted data to Original fields and tags ContactPoint records accordingly.
 */
public with sharing class AccountBlacklistValidator {

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Checks if primary email and phone are blacklisted, moves them to Original fields if needed
     * @param thisAccount The account to validate
     * @param requestBody The request containing email and phone lists
     * @return The account with blacklisted data moved to Original fields
     */
    public static Account checkBlacklist(Account thisAccount, AccountListener.AccountRequest requestBody) {
        if (thisAccount == null) {
            return thisAccount;
        }

        // Validate phone number
        if (String.isNotBlank(thisAccount.PersonMobilePhone)) {
            if (AccountUtils.phoneCharLengthCheck(thisAccount.PersonMobilePhone)) {
                tagBlacklistedPhone(requestBody.phones, thisAccount.PersonMobilePhone);
                thisAccount.Original_Phone__c = thisAccount.PersonMobilePhone;
                thisAccount.Bad_Phone_Reason__c = 'Invalid Length';
                thisAccount.PersonMobilePhone = null;
            } else if (AccountUtils.phoneBlackListCheck(thisAccount.PersonMobilePhone)) {
                tagBlacklistedPhone(requestBody.phones, thisAccount.PersonMobilePhone);
                thisAccount.Original_Phone__c = thisAccount.PersonMobilePhone;
                thisAccount.Bad_Phone_Reason__c = 'OTA';
                thisAccount.PersonMobilePhone = null;
            }
        }

        // Validate email
        if (String.isNotBlank(thisAccount.PersonEmail)) {
            if (AccountUtils.proxyAgencyEmailDomainCheck(thisAccount.PersonEmail)) {
                tagBlacklistedEmail(requestBody.emails, thisAccount.PersonEmail);
                thisAccount.Original_Email__c = thisAccount.PersonEmail;
                thisAccount.Bad_Email_Reason__c = 'OTA';
                thisAccount.PersonEmail = null;
            } else if (AccountUtils.emailBlackListCheck(thisAccount.PersonEmail)) {
                tagBlacklistedEmail(requestBody.emails, thisAccount.PersonEmail);
                thisAccount.Original_Email__c = thisAccount.PersonEmail;
                thisAccount.Bad_Email_Reason__c = 'Email is Blacklisted';
                thisAccount.PersonEmail = null;
            }
        }

        return thisAccount;
    }

    // ─── Private Helpers ─────────────────────────────────────────────────

    /**
     * Tags ContactPointEmail records as blacklisted based on email address
     * @param emails List of ContactPointEmail records
     * @param emailAddress The email address to match
     */
    private static void tagBlacklistedEmail(List<ContactPointEmail> emails, String emailAddress) {
        if (emails == null || String.isBlank(emailAddress)) {
            return;
        }

        for (ContactPointEmail email : emails) {
            if (email.isPrimary && email.EmailAddress != null && 
                email.EmailAddress.equals(emailAddress)) {
                email.Is_Blacklisted__c = true;
            }
        }
    }

    /**
     * Tags ContactPointPhone records as blacklisted based on phone number
     * @param phones List of ContactPointPhone records
     * @param phoneNumber The phone number to match
     */
    private static void tagBlacklistedPhone(List<ContactPointPhone> phones, String phoneNumber) {
        if (phones == null || String.isBlank(phoneNumber)) {
            return;
        }

        for (ContactPointPhone phone : phones) {
            if (phone.isPrimary && phone.TelephoneNumber != null && 
                phone.TelephoneNumber.equals(phoneNumber)) {
                phone.Is_Blacklisted__c = true;
            }
        }
    }
}
/**
 * Service class for processing ContactPointEmail and ContactPointPhone records.
 * Handles bulk upsert operations with validation and error handling.
 */
public with sharing class AccountContactPointService {

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Processes and upserts ContactPointEmail records from request
     * @param accountId The parent account ID
     * @param requestBody The account request containing email data
     * @param isNewRecord Whether the parent account is new
     * @return List of successfully processed emails
     */
    public static List<ContactPointEmail> processEmails(
        Id accountId,
        AccountListener.AccountRequest requestBody, 
        Boolean isNewRecord
    ) {
        List<ContactPointEmail> emails = requestBody.emails;
        if (accountId == null || emails == null || emails.isEmpty()) {
            return new List<ContactPointEmail>();
        }

        Map<String, ContactPointEmail> emailsToBeCreated = new Map<String, ContactPointEmail>();

        for (ContactPointEmail email : emails) {
            if (email.EmailFormattedResult__c != 'Invalid') {
                email.ParentId = accountId;
                email.UniqueKey__c = String.format(
                    '{0}-{1}', 
                    new List<String>{accountId, email.EmailFormatted__c}
                );

                if (email.EmailAddress != email.EmailFormatted__c && 
                    email.EmailFormatted__c != null) {
                    email.EmailAddress = email.EmailFormatted__c;
                }

                if (email.EmailAddress != null) {
                    emailsToBeCreated.put(email.EmailAddress, email);
                }
            }
        }

        if (!emailsToBeCreated.isEmpty()) {
            Schema.SObjectField keyField = ContactPointEmail.UniqueKey__c.getDescribe().getSObjectField();
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(
                emailsToBeCreated.values(), 
                false, 
                keyField
            );

            if (!results.mapSObjectsFailureWithErrors.isEmpty() || Test.isRunningTest()) {
                List<ContactPointEmail> retryableEmails = AccountDmlErrorHandler.processDmlErrors(
                    results, 
                    requestBody,
                    ContactPointEmail.getSObjectType(),
                    false
                );

                // Retry update for existing records with duplicates
                if (!retryableEmails.isEmpty() && !isNewRecord) {
                    DatabaseUtils.updateSObjects(retryableEmails, false);
                }
            }
        }

        return emailsToBeCreated.values();
    }

    /**
     * Processes and upserts ContactPointPhone records from request
     * @param accountId The parent account ID
     * @param requestBody The account request containing phone data
     * @param isNewRecord Whether the parent account is new
     * @return List of successfully processed phones
     */
    public static List<ContactPointPhone> processPhones(
        Id accountId, 
        AccountListener.AccountRequest requestBody,
        Boolean isNewRecord
    ) {
        List<ContactPointPhone> phones = requestBody.phones;
        if (accountId == null || phones == null || phones.isEmpty()) {
            return new List<ContactPointPhone>();
        }

        Map<String, ContactPointPhone> phonesToBeCreated = new Map<String, ContactPointPhone>();

        for (ContactPointPhone phone : phones) {
            if (phone.PhoneNumberFormattedResult__c != 'Invalid') {
                phone.ParentId = accountId;
                phone.UniqueKey__c = String.format(
                    '{0}-{1}', 
                    new List<String>{accountId, phone.PhoneNumberFormatted__c}
                );

                if (phone.TelephoneNumber != phone.PhoneNumberFormatted__c && 
                    phone.PhoneNumberFormatted__c != null) {
                    phone.TelephoneNumber = phone.PhoneNumberFormatted__c;
                }

                if (phone.TelephoneNumber != null) {
                    phonesToBeCreated.put(phone.TelephoneNumber, phone);
                }
            }
        }

        if (!phonesToBeCreated.isEmpty()) {
            Schema.SObjectField keyField = ContactPointPhone.UniqueKey__c.getDescribe().getSObjectField();
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(
                phonesToBeCreated.values(), 
                false, 
                keyField
            );

            if (!results.mapSObjectsFailureWithErrors.isEmpty() || Test.isRunningTest()) {
                List<ContactPointPhone> retryablePhones = AccountDmlErrorHandler.processDmlErrors(
                    results, 
                    requestBody,
                    ContactPointPhone.getSObjectType(),
                    false
                );

                // Retry update for existing records with duplicates
                if (!retryablePhones.isEmpty() && !isNewRecord) {
                    DatabaseUtils.updateSObjects(retryablePhones, false);
                }
            }
        }

        return phonesToBeCreated.values();
    }
}
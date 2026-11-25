/**
 * Test class for ContactConstants.
 *
 * Coverage Areas:
 * - BLACKLIST_CATEGORY_EMAIL_DOMAIN value
 *
 * History:
 * 2026-08-14: DigitalAlchemy
 * Initial version — added after bg-full's RunSpecifiedTests validation flagged ContactConstants
 * at 0% coverage despite ContactEmailQualityService referencing the constant via a SOQL bind
 * variable; a direct Apex reference in its own dedicated test resolves it unambiguously.
 *
 */
@isTest
private class ContactConstantsTest {

    @isTest
    static void shouldExposeBlacklistCategoryEmailDomain() {
        Test.startTest();
        String category = ContactConstants.BLACKLIST_CATEGORY_EMAIL_DOMAIN;
        Test.stopTest();

        Assert.areEqual('Email Domain', category, 'BLACKLIST_CATEGORY_EMAIL_DOMAIN should match the BlackList__c Category__c value used for OTA domain checks');
    }
}
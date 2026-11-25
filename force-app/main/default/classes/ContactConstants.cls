/**
 * Static strings and literals tied to the Contact object.
 *
 * This service can be called by:
 * - ContactSelector
 * - ContactEmailQualityService
 * - AccountTriggerHandler
 *
 * Key Features:
 * - BlackList__c Category__c value used by the IsOTAAddress__c domain check — reused rather than
 *   inlined so ContactEmailQualityService (and AccountUtils.proxyAgencyEmailDomainCheck, which
 *   uses the same literal) stay in sync if this category value is ever renamed.
 *
 * @group Contact
 * @see ContactEmailQualityService
 *
 * History:
 * 2026-08-13: DigitalAlchemy
 * Initial version — added while building the Contact email-quality / Marketing Cloud
 * sync-gate fields (IsOTAAddress__c, EmailSuppressed__c, Duplicate_Flag__c, Sync_To_MC__c).
 *
 * 2026-08-13: DigitalAlchemy
 * Caller updated from ContactTriggerHandler to AccountTriggerHandler — ContactTrigger was
 * removed after confirming it never fires for Person Account Contacts in this org.
 *
 * 2026-08-14: DigitalAlchemy
 * Added BLACKLIST_CATEGORY_EMAIL_DOMAIN — the class was previously empty (reserved for future
 * use), which bg-full's RunSpecifiedTests validation flagged as 0% test coverage. Promoting the
 * 'Email Domain' literal already duplicated between ContactEmailQualityService and AccountUtils
 * out of ContactEmailQualityService's inline SOQL fixes both the coverage gap and the magic string.
 *
 */
public with sharing class ContactConstants {

    // ─── Public API ──────────────────────────────────────────────────────────

    // ─── Constants ───────────────────────────────────────────────────────────

    // BlackList__c.Category__c value for OTA/proxy-agency email domains. Assigned via a static
    // initializer block rather than an inline field default — a bare field-level assignment has
    // zero lines Salesforce's coverage tool treats as executable, which fails RunSpecifiedTests'
    // per-class coverage gate outright regardless of how many tests reference the constant.
    public static final String BLACKLIST_CATEGORY_EMAIL_DOMAIN;
    static {
        BLACKLIST_CATEGORY_EMAIL_DOMAIN = 'Email Domain';
    }
}
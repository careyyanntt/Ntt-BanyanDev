/**
 * Centralises all SOQL for the Contact object.
 * No service or trigger handler may issue inline SOQL against Contact directly — all queries go through this selector.
 *
 * This selector can be called by:
 * - ContactEmailQualityService
 *
 * Key Features:
 * - Interface + singleton factory pattern enables test mocking via setInstance()
 * - Duplicate-email lookup returns every matching Contact (not capped) with CreatedDate and its
 *   current Duplicate_Flag__c, so the caller can determine creation order and which siblings
 *   already need demoting — callers must exclude the record under evaluation themselves, since a
 *   single record set can't safely assume which row is "self"
 * - without sharing: duplicate-email and suppression-list checks must see every Contact regardless of the
 *   running user's sharing access, since ContactTrigger fires from system-context integration paths
 *   (PMS/reservation sync, Member Portal, VISA batch, phone enrollment) as well as interactive edits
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
 * selectContactsByEmails now also selects Duplicate_Flag__c — ContactEmailQualityService needs
 * it to know which existing siblings are already correctly flagged versus which ones a newer
 * duplicate has just superseded and still need demoting.
 *
 * 2026-08-13: DigitalAlchemy
 * Removed selectContactsForEmailQualityBackfill — scope narrowed to forward-facing only per BG;
 * the one-time historical backfill it supported was dropped (Albert/MC owns that separately).
 *
 * 2026-08-13: DigitalAlchemy
 * Added selectContactsByIds — Sync_To_MC__c's bounce criterion reads the standard
 * Contact.IsEmailBounced checkbox, which has no Person-Account __pc mirror on Account (only
 * PersonEmailBouncedReason/Date do), so ContactEmailQualityService needs to query back to
 * Contact via PersonContactId for this one criterion.
 *
 */
public without sharing class ContactSelector {

    // ─── Public API ──────────────────────────────────────────────────────────

    public interface IContactSelector {
        List<Contact> selectContactsByEmails(Set<String> emails);
        List<Email_Validation_Supp__c> selectSuppressionByEmails(Set<String> emails);
        List<Contact> selectContactsByIds(Set<Id> contactIds);
    }

    @TestVisible
    private static IContactSelector instance;

    public static IContactSelector getInstance(){
        if(ContactSelector.instance == null) setInstance(new ContactSelectorImpl());
        return ContactSelector.instance;
    }
    public static void setInstance(IContactSelector thisInstance){
        ContactSelector.instance = thisInstance;
    }
    public ContactSelector() {}

    // Every Contact currently on file with one of the given emails — includes the record(s)
    // under evaluation, so callers must exclude their own Id(s) when checking for duplicates.
    public static List<Contact> selectContactsByEmails(Set<String> emails){
        return getInstance().selectContactsByEmails(emails);
    }

    // Cendyn suppression-list rows (Email_Validation_Supp__c) matching the given emails.
    public static List<Email_Validation_Supp__c> selectSuppressionByEmails(Set<String> emails){
        return getInstance().selectSuppressionByEmails(emails);
    }

    // Contacts matching the given Ids, with the standard IsEmailBounced checkbox — used to read
    // bounce status for a Person Account via its PersonContactId, since that standard field has
    // no __pc mirror on Account.
    public static List<Contact> selectContactsByIds(Set<Id> contactIds){
        return getInstance().selectContactsByIds(contactIds);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    public class ContactSelectorImpl implements IContactSelector {
        public List<Contact> selectContactsByEmails(Set<String> emails){
            if(emails == null || emails.isEmpty()) return new List<Contact>();
            return [
                SELECT Id, Email, CreatedDate, Duplicate_Flag__c
                FROM Contact
                WHERE Email IN :emails
            ];
        }

        public List<Email_Validation_Supp__c> selectSuppressionByEmails(Set<String> emails){
            if(emails == null || emails.isEmpty()) return new List<Email_Validation_Supp__c>();
            return [
                SELECT email__c, suppyn__c
                FROM Email_Validation_Supp__c
                WHERE email__c IN :emails
            ];
        }

        public List<Contact> selectContactsByIds(Set<Id> contactIds){
            if(contactIds == null || contactIds.isEmpty()) return new List<Contact>();
            return [
                SELECT Id, IsEmailBounced
                FROM Contact
                WHERE Id IN :contactIds
            ];
        }
    }
}
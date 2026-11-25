/**
 * Evaluates the four Contact email-quality fields that gate Marketing Cloud sync eligibility,
 * for every new and updated Person Account going forward. Historical/pre-existing data is out
 * of scope here — BG (Albert/MC) owns backfilling that separately.
 *
 * Operates on Account, not Contact, and writes the Person-Account __pc mirror fields
 * (IsOTAAddress__pc, EmailSuppressed__pc, Duplicate_Flag__pc, Sync_To_MC__pc) rather than the
 * native Contact fields directly. This is deliberate, not a style choice: ContactTrigger does
 * not fire for Person Account Contacts in this org — confirmed empirically (insert Account,
 * update Account.PersonEmail, and even a direct update on the Person-Account-linked Contact all
 * produced zero ContactTrigger invocation; only a genuinely standalone, non-Person-Account
 * Contact fires it). AccountTriggerHandler does fire reliably, and the __pc fields are the same
 * underlying storage as the native Contact fields, so writing them here is equivalent to writing
 * the Contact record directly.
 *
 * This service can be called by:
 * - AccountTriggerHandler — evaluate() from beforeInsert/beforeUpdate,
 *   demoteSupersededSiblings() from afterInsert/afterUpdate (see that method's doc for why the
 *   split matters)
 *
 * Key Features:
 * - IsOTAAddress__pc — domain check against BlackList__c (Category__c = 'Email Domain'), the
 *   same source AccountUtils.proxyAgencyEmailDomainCheck already uses for Account/Reservation.
 *   Re-implemented in-memory here (not calling AccountUtils per record) because
 *   AccountUtils.proxyAgencyEmailDomainCheck issues its own SOQL on every call — fine for its
 *   original single-record call site, but calling it once per Account in a loop blew the 100-query
 *   limit at 200 records in testing. This service queries BlackList__c once for the whole batch.
 * - EmailSuppressed__pc — matches against Email_Validation_Supp__c (Cendyn suppression list) by
 *   lower-cased email, true when suppyn__c is true.
 * - Duplicate_Flag__pc — among every Contact sharing an email, the most-recently-created one
 *   survives as sync-eligible (False); every earlier one is flagged True (BG: newer duplicate
 *   usually reflects the more complete/current record, e.g. a proper enrollment superseding an
 *   old thin non-member guest shell). Compares CreatedDate against existing Contacts and, for
 *   records not yet persisted (insert context, CreatedDate still null), against sibling emails
 *   elsewhere in the same batch — see isDuplicateEmail. When a batch record supersedes an
 *   existing Contact sibling that isn't part of Trigger.new, that sibling is demoted with a
 *   direct Contact DML update (no Contact trigger exists to worry about re-firing).
 * - Sync_To_MC__pc — true only when every exclusion criterion is clear; see calculateSyncToMC.
 *   PersonHasOptedOutOfEmail, IsEmailHardBounced__pc, IsEmailHeld__pc and Contact.IsEmailBounced
 *   (the standard field — no __pc mirror exists for it, so it's queried back via
 *   PersonContactId, see buildBouncedContactIds) are populated upstream (Cinnox/WeChat/Marketing
 *   Cloud) — this service only reads them.
 *
 * @group Contact
 * @see ContactSelector
 *
 * History:
 * 2026-08-13: DigitalAlchemy
 * Initial version — added while building the Contact email-quality / Marketing Cloud
 * sync-gate fields (IsOTAAddress__c, EmailSuppressed__c, Duplicate_Flag__c, Sync_To_MC__c).
 *
 * 2026-08-13: DigitalAlchemy
 * Fixed isDuplicateEmail — the first version flagged every Contact in a duplicate-email group
 * as True (including the original, legitimate one), since it only asked "does another Id with
 * this email exist" without any notion of who was created first. Because Duplicate_Flag__c
 * feeds Sync_To_MC__c and Sync_To_MC__c = false drives an actual delete on the Marketing Cloud
 * side, that would have wrongly queued the correct record for deletion alongside the real
 * duplicate. Now compares CreatedDate so only one Contact per email survives as sync-eligible.
 *
 * 2026-08-13: DigitalAlchemy
 * Survivorship direction flipped from earliest-created to latest-created per BG (a newer
 * duplicate is more likely to be the complete/current record). This also required demoting
 * superseded siblings via a direct DML update, since mutating fields in memory has no effect on
 * a record outside Trigger.new.
 *
 * 2026-08-13: DigitalAlchemy
 * Scope narrowed to forward-facing only per BG — historical backfill dropped, Albert/MC owns
 * that separately.
 *
 * 2026-08-13: DigitalAlchemy
 * Rebuilt to operate on Account instead of Contact, writing the __pc mirror fields, after
 * confirming ContactTrigger never fires for Person Account Contacts in this org. Also fixed a
 * bulk-safety bug: the OTA domain check now queries BlackList__c once per batch instead of once
 * per record via AccountUtils.proxyAgencyEmailDomainCheck.
 *
 * 2026-08-13: DigitalAlchemy
 * Split the sibling-demotion DML out of evaluate() into its own demoteSupersededSiblings()
 * method, called from after-context instead of before-context. Confirmed empirically that
 * Person Account saves can run before-triggers through an internal duplicate-check trial pass
 * that gets discarded before the real save — a Contact DML issued during that trial pass
 * reported success at the time but never actually persisted. After-triggers fire once, post-commit.
 *
 * 2026-08-13: DigitalAlchemy
 * Bounce source confirmed as the standard Contact.IsEmailBounced field per BG. It has no
 * Person-Account __pc mirror on Account (confirmed via describe — only
 * PersonEmailBouncedReason/Date exist there), so isBounced now reads a pre-fetched set of
 * bounced Contact Ids (via PersonContactId) instead of a custom Account field.
 *
 * 2026-08-14: DigitalAlchemy
 * buildBlacklistedDomains now reads Category__c via ContactConstants.BLACKLIST_CATEGORY_EMAIL_DOMAIN
 * instead of an inline 'Email Domain' literal — also fixes ContactConstants showing 0% coverage
 * during bg-full's RunSpecifiedTests validation (it had no executable statements at all before this).
 *
 */
public with sharing class ContactEmailQualityService {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Evaluates and stamps IsOTAAddress__pc, Duplicate_Flag__pc, EmailSuppressed__pc and
     * Sync_To_MC__pc directly on each Account in the list. Call from beforeInsert/beforeUpdate —
     * mutating fields on the record being saved needs no separate DML. Bulk-safe — issues at
     * most four queries regardless of list size.
     * @param accounts Accounts (Person Accounts) to evaluate; each record is mutated in place.
     */
    public static void evaluate(List<Account> accounts){
        if(accounts == null || accounts.isEmpty()) return;

        Set<String> emails = new Set<String>();
        for(Account thisAccount : accounts){
            if(String.isNotBlank(thisAccount.PersonEmail)) emails.add(thisAccount.PersonEmail);
        }

        Map<String, List<Contact>> existingByEmail = buildExistingContactsByEmail(emails);
        Map<String, List<Integer>> batchIndicesByEmail = buildBatchIndicesByEmail(accounts);
        Map<String, Boolean> suppressedByEmail = buildSuppressedByEmail(emails);
        Set<String> blacklistedDomains = buildBlacklistedDomains();
        Set<Id> bouncedContactIds = buildBouncedContactIds(accounts);

        for(Integer i = 0; i < accounts.size(); i++){
            Account thisAccount = accounts[i];
            Boolean isOTA        = isOTADomain(thisAccount.PersonEmail, blacklistedDomains);
            Boolean isDuplicate  = isDuplicateEmail(thisAccount, i, accounts, existingByEmail, batchIndicesByEmail);
            Boolean isSuppressed = isEmailSuppressed(thisAccount.PersonEmail, suppressedByEmail);
            Boolean isBounced    = thisAccount.PersonContactId != null && bouncedContactIds.contains(thisAccount.PersonContactId);

            thisAccount.IsOTAAddress__pc    = isOTA;
            thisAccount.Duplicate_Flag__pc  = isDuplicate;
            thisAccount.EmailSuppressed__pc = isSuppressed;
            thisAccount.Sync_To_MC__pc      = calculateSyncToMC(thisAccount, isOTA, isDuplicate, isSuppressed, isBounced);
        }
    }

    /**
     * Demotes any existing Contact sibling that this batch of Accounts supersedes (an existing
     * survivor outranked by a newer duplicate). Call from afterInsert/afterUpdate, not
     * before-context: Person Account saves can run beforeInsert/beforeUpdate through an internal
     * duplicate-check trial pass that gets discarded before the real save — confirmed
     * empirically, a Contact DML issued during that trial pass silently never persists even
     * though DatabaseUtils reports success at the time. After-triggers fire once, post-commit,
     * with real final Ids/CreatedDates, so the demotion DML issued here actually sticks.
     * @param accounts Accounts (Person Accounts) already evaluated via evaluate() in this transaction.
     */
    public static void demoteSupersededSiblings(List<Account> accounts){
        if(accounts == null || accounts.isEmpty()) return;

        Set<String> emails = new Set<String>();
        for(Account thisAccount : accounts){
            if(String.isNotBlank(thisAccount.PersonEmail)) emails.add(thisAccount.PersonEmail);
        }

        Map<String, List<Contact>> existingByEmail = buildExistingContactsByEmail(emails);
        List<Contact> supersededSiblings = findAndFlagSupersededSiblings(accounts, existingByEmail);
        if(!supersededSiblings.isEmpty()){
            DatabaseUtils.updateSObjects(supersededSiblings, false);
        }
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Maps lower-cased email -> every existing Contact on file with that email, with CreatedDate
    // and current Duplicate_Flag__c so the caller can determine creation order and which
    // siblings already need demoting.
    private static Map<String, List<Contact>> buildExistingContactsByEmail(Set<String> emails){
        Map<String, List<Contact>> existingByEmail = new Map<String, List<Contact>>();
        for(Contact existingContact : ContactSelector.selectContactsByEmails(emails)){
            if(String.isBlank(existingContact.Email)) continue;
            String key = existingContact.Email.toLowerCase();
            if(!existingByEmail.containsKey(key)) existingByEmail.put(key, new List<Contact>());
            existingByEmail.get(key).add(existingContact);
        }
        return existingByEmail;
    }

    // Maps lower-cased email -> list positions of every Account in this same evaluate() call
    // sharing that email. Only relevant for not-yet-persisted records (insert context), where
    // CreatedDate is still null for everyone and list order is the only available tiebreaker.
    private static Map<String, List<Integer>> buildBatchIndicesByEmail(List<Account> accounts){
        Map<String, List<Integer>> batchIndicesByEmail = new Map<String, List<Integer>>();
        for(Integer i = 0; i < accounts.size(); i++){
            Account thisAccount = accounts[i];
            if(String.isBlank(thisAccount.PersonEmail)) continue;
            String key = thisAccount.PersonEmail.toLowerCase();
            if(!batchIndicesByEmail.containsKey(key)) batchIndicesByEmail.put(key, new List<Integer>());
            batchIndicesByEmail.get(key).add(i);
        }
        return batchIndicesByEmail;
    }

    // Maps lower-cased email -> true when Email_Validation_Supp__c.suppyn__c is true for that email.
    private static Map<String, Boolean> buildSuppressedByEmail(Set<String> emails){
        Map<String, Boolean> suppressedByEmail = new Map<String, Boolean>();
        for(Email_Validation_Supp__c suppRow : ContactSelector.selectSuppressionByEmails(emails)){
            if(String.isBlank(suppRow.email__c) || suppRow.suppyn__c != true) continue;
            suppressedByEmail.put(suppRow.email__c.toLowerCase(), true);
        }
        return suppressedByEmail;
    }

    // Every BlackList__c Email Domain value, lower-cased, queried once for the whole batch.
    private static Set<String> buildBlacklistedDomains(){
        Set<String> domains = new Set<String>();
        for(BlackList__c blEntry : [SELECT Value__c FROM BlackList__c WHERE Category__c = :ContactConstants.BLACKLIST_CATEGORY_EMAIL_DOMAIN]){
            if(String.isNotBlank(blEntry.Value__c)) domains.add(blEntry.Value__c.trim().toLowerCase());
        }
        return domains;
    }

    // Contact Ids (via PersonContactId) where the standard IsEmailBounced checkbox is true.
    // Not-yet-persisted Accounts have no PersonContactId yet, so they're simply absent here —
    // isBounced treats that as false, which is correct: a brand-new record can't have bounced.
    private static Set<Id> buildBouncedContactIds(List<Account> accounts){
        Set<Id> contactIds = new Set<Id>();
        for(Account thisAccount : accounts){
            if(thisAccount.PersonContactId != null) contactIds.add(thisAccount.PersonContactId);
        }

        Set<Id> bouncedContactIds = new Set<Id>();
        for(Contact thisContact : ContactSelector.selectContactsByIds(contactIds)){
            if(thisContact.IsEmailBounced == true) bouncedContactIds.add(thisContact.Id);
        }
        return bouncedContactIds;
    }

    // Mirrors AccountUtils.proxyAgencyEmailDomainCheck's domain-extraction rules, matching
    // against the pre-fetched domain set instead of querying BlackList__c per call.
    private static Boolean isOTADomain(String email, Set<String> blacklistedDomains){
        if(String.isBlank(email)) return false;
        String trimmed = email.trim().deleteWhitespace();
        Integer atIndex = trimmed.lastIndexOf('@');
        if(atIndex == -1 || atIndex == trimmed.length() - 1) return false;
        String domain = trimmed.substring(atIndex + 1).trim().toLowerCase();
        if(String.isBlank(domain)) return false;
        return blacklistedDomains.contains(domain);
    }

    // True unless thisAccount is the most-recently-created record holding this email. The
    // latest survives as sync-eligible (False); every earlier one — whether it already existed
    // in the database or is being inserted alongside it in this same batch — is flagged True. A
    // not-yet-persisted record (insert context, CreatedDate still null) is always more recent
    // than any already-persisted sibling, since it's being created right now.
    private static Boolean isDuplicateEmail(
        Account thisAccount,
        Integer thisIndex,
        List<Account> batchAccounts,
        Map<String, List<Contact>> existingByEmail,
        Map<String, List<Integer>> batchIndicesByEmail
    ){
        if(String.isBlank(thisAccount.PersonEmail)) return false;
        String key = thisAccount.PersonEmail.toLowerCase();
        Datetime myCreated = thisAccount.CreatedDate; // null when thisAccount has not been inserted yet

        if(myCreated != null){
            List<Contact> existingSiblings = existingByEmail.get(key);
            if(existingSiblings != null){
                for(Contact sibling : existingSiblings){
                    if(sibling.Id == thisAccount.PersonContactId) continue;
                    if(sibling.CreatedDate > myCreated) return true;
                    if(sibling.CreatedDate == myCreated && String.valueOf(sibling.Id) > String.valueOf(thisAccount.PersonContactId)) return true;
                }
            }
        }

        // Only matters when thisAccount isn't persisted yet — break ties against other new
        // records sharing this email in the same insert by list position (last wins).
        if(myCreated == null){
            List<Integer> batchIndices = batchIndicesByEmail.get(key);
            if(batchIndices != null){
                for(Integer otherIndex : batchIndices){
                    if(otherIndex == thisIndex) continue;
                    Account other = batchAccounts[otherIndex];
                    if(other.Id != null) continue; // already-persisted records never outrank a fresh insert
                    if(otherIndex > thisIndex) return true;
                }
            }
        }

        return false;
    }

    // An Account in this batch that ends up as the survivor (Duplicate_Flag__pc = false) may
    // outrank an existing Contact sibling sitting outside this batch that's still flagged false
    // in the database — that sibling was the previous survivor and is now superseded. It isn't
    // part of Trigger.new, so mutating it in memory has no effect on what gets persisted; this
    // method computes and mutates it, and the caller issues the DML.
    private static List<Contact> findAndFlagSupersededSiblings(List<Account> accounts, Map<String, List<Contact>> existingByEmail){
        Set<Id> batchContactIds = new Set<Id>();
        for(Account thisAccount : accounts){
            if(thisAccount.PersonContactId != null) batchContactIds.add(thisAccount.PersonContactId);
        }

        List<Contact> superseded = new List<Contact>();
        for(Account thisAccount : accounts){
            if(String.isBlank(thisAccount.PersonEmail) || thisAccount.Duplicate_Flag__pc == true) continue;

            List<Contact> siblings = existingByEmail.get(thisAccount.PersonEmail.toLowerCase());
            if(siblings == null) continue;

            for(Contact sibling : siblings){
                if(sibling.Id == thisAccount.PersonContactId) continue;
                if(batchContactIds.contains(sibling.Id)) continue; // handled by the main evaluation loop
                if(sibling.Duplicate_Flag__c == true) continue; // already correctly flagged

                sibling.Duplicate_Flag__c = true;
                sibling.Sync_To_MC__c = false; // Duplicate_Flag__c = true is itself a hard sync exclusion
                superseded.add(sibling);
            }
        }
        return superseded;
    }

    private static Boolean isEmailSuppressed(String email, Map<String, Boolean> suppressedByEmail){
        if(String.isBlank(email)) return false;
        return suppressedByEmail.containsKey(email.toLowerCase());
    }

    // Sync_To_MC__pc is true only when every exclusion criterion is clear.
    private static Boolean calculateSyncToMC(Account thisAccount, Boolean isOTA, Boolean isDuplicate, Boolean isSuppressed, Boolean isBounced){
        if(String.isBlank(thisAccount.PersonEmail))            return false;
        if(thisAccount.PersonHasOptedOutOfEmail == true)       return false;
        if(isBounced)                                          return false;
        if(isOTA)                                              return false;
        if(thisAccount.IsEmailHeld__pc == true)                return false;
        if(thisAccount.IsEmailHardBounced__pc == true)         return false;
        if(isSuppressed)                                       return false;
        if(isDuplicate)                                        return false;
        return true;
    }
}
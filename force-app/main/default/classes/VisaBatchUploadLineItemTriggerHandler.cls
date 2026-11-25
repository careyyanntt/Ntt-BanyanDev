/**
 * Trigger handler for VisaBatchUploadLineItem__c.
 * On before insert, normalizes cardholder-type short codes and strips non-romanized
 * characters from names, then groups incoming line items by BatchReference__c and
 * creates a parent VisaBatchUpload__c record if one does not already exist for that
 * reference. Also stamps the parent lookup on each child before save — no second
 * DML update needed.
 *
 * This service can be called by:
 * - VisaBatchUploadLineItemTrigger
 *
 * Key Features:
 * - Auto-creates VisaBatchUpload__c parent keyed on BatchReference__c (External ID)
 * - Bulkified: one SOQL + one DML per Mixed-flip pass, regardless of batch size
 * - Derives VoucherType__c on parent from the child type(s) seen for that reference —
 *   stamps TYPE_MIXED the moment a reference carries more than one cardholder type,
 *   whether in the same transaction or a later chunk against an existing parent
 * - Normalizes CardholderType__c short-code aliases (VIPP/VI) to the canonical
 *   picklist values — the single choke point common to the CSV upload LWC, Data
 *   Loader imports, and manual record entry
 * - Strips non-romanized characters from FirstName__c/LastName__c as a defense-in-depth
 *   safeguard for insert paths that bypass the LWC's own scrubbing
 *
 * @group VisaPartnership
 * @see VisaBatchUploadLineItemTrigger
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-24: DigitalAlchemy
 * BG feedback — short-code CardholderType__c aliases (VIPP = VISA VIP A, VI = VISA
 * VIP B) and non-romanized character stripping on names, both normalized here so
 * every insert path (LWC, Data Loader, manual entry) gets identical treatment.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation per BG UAT feedback: the CSV LWC no longer splits a
 * mixed-type file into two suffixed batch references (docs/rca or TD update pending),
 * so one BatchReference__c can now legitimately carry both cardholder types. Parent
 * VoucherType__c derivation reworked from "first child's type wins" (silently wrong
 * for a mixed file) to: stamp VisaBatchUploadConstants.TYPE_MIXED when more than one
 * distinct CardholderType__c is seen for a reference, whether that happens within one
 * insert transaction (doCreateParentIfAbsent) or across chunks arriving in separate
 * transactions against an already-existing parent (doFlagMixedTypeIfNeeded — flips a
 * single-type parent to Mixed the moment a second type appears under its reference).
 * VoucherType__c is display/reporting only — VisaCardholderBatch branches on each line
 * item's own CardholderType__c, never the parent's.
 *
 */
public with sharing class VisaBatchUploadLineItemTriggerHandler extends TriggerHandler {

    public List<VisaBatchUploadLineItem__c> newRecords = Trigger.new;

    // Short-code aliases accepted in the CardholderType__c column — normalized to the
    // canonical picklist values before the parent-type derivation below reads them.
    // Keyed lower-case; matched case-insensitively (trim + lowercase at lookup time).
    private static final Map<String, String> CARDHOLDER_TYPE_ALIASES = new Map<String, String>{
        'vipp' => VisaBatchUploadConstants.TYPE_VISA_VIP_A,
        'vi'   => VisaBatchUploadConstants.TYPE_VISA_VIP_B
    };

    // Allow-list for names: Latin letters, accented Latin (Latin-1 Supplement / Latin
    // Extended-A), space, hyphen, apostrophe, period. Everything else (CJK, Cyrillic,
    // etc.) is stripped — precaution per BG (2026-07-24), e.g. "䢖guo" -> "guo".
    private static final Pattern NON_ROMANIZED_PATTERN =
        Pattern.compile('[^A-Za-z\\u00C0-\\u00FF\\u0100-\\u017F\'\\-. ]');

    // ─── Public API ──────────────────────────────────────────────────────────

    public override void beforeInsert() {
        this.doNormalizeFields();
        this.doCreateParentIfAbsent();
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Normalizes CardholderType__c aliases and strips non-romanized characters from
    // names on every incoming record, before the parent-type derivation below reads
    // CardholderType__c.
    private void doNormalizeFields() {
        for (VisaBatchUploadLineItem__c item : this.newRecords) {
            if (String.isNotBlank(item.CardholderType__c)) {
                String aliasKey = item.CardholderType__c.trim().toLowerCase();
                if (CARDHOLDER_TYPE_ALIASES.containsKey(aliasKey)) {
                    item.CardholderType__c = CARDHOLDER_TYPE_ALIASES.get(aliasKey);
                }
            }
            if (String.isNotBlank(item.FirstName__c)) {
                item.FirstName__c = stripNonRomanized(item.FirstName__c);
            }
            if (String.isNotBlank(item.LastName__c)) {
                item.LastName__c = stripNonRomanized(item.LastName__c);
            }
        }
    }

    private static String stripNonRomanized(String value) {
        String stripped = NON_ROMANIZED_PATTERN.matcher(value).replaceAll('');
        return stripped.normalizeSpace();
    }

    private void doCreateParentIfAbsent() {
        Set<String> incomingRefs = new Set<String>();
        for (VisaBatchUploadLineItem__c item : this.newRecords) {
            if (String.isNotBlank(item.BatchReference__c)) {
                incomingRefs.add(item.BatchReference__c);
            }
        }
        if (incomingRefs.isEmpty()) return;

        Map<String, VisaBatchUpload__c> existingByRef = new Map<String, VisaBatchUpload__c>();
        for (VisaBatchUpload__c parent : VisaBatchUploadSelector.selectByBatchReferences(incomingRefs)) {
            existingByRef.put(parent.BatchReference__c, parent);
        }

        // Distinct cardholder types seen per ref IN THIS TRANSACTION — a single-type
        // parent still stamps that one type; a ref carrying more than one type this
        // transaction (or introducing a second type against an already-existing
        // single-type parent) stamps/flips to TYPE_MIXED below (2026-07-29, single-
        // record consolidation — one BatchReference__c may now legitimately mix types).
        Map<String, Set<String>> typesByRef = new Map<String, Set<String>>();
        for (VisaBatchUploadLineItem__c item : this.newRecords) {
            if (String.isBlank(item.BatchReference__c) || String.isBlank(item.CardholderType__c)) continue;
            if (!typesByRef.containsKey(item.BatchReference__c)) {
                typesByRef.put(item.BatchReference__c, new Set<String>());
            }
            typesByRef.get(item.BatchReference__c).add(item.CardholderType__c);
        }

        List<VisaBatchUpload__c> parentsToCreate = new List<VisaBatchUpload__c>();
        for (String ref : incomingRefs) {
            if (!existingByRef.containsKey(ref)) {
                parentsToCreate.add(new VisaBatchUpload__c(
                    BatchReference__c = ref,
                    Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
                    UploadedDate__c   = DateTime.now(),
                    VoucherType__c    = resolveVoucherType(typesByRef.get(ref))
                ));
            }
        }

        if (!parentsToCreate.isEmpty()) {
            DatabaseUtils.insertSObjects(parentsToCreate, true);
            for (VisaBatchUpload__c parent : parentsToCreate) {
                existingByRef.put(parent.BatchReference__c, parent);
            }
        }

        for (VisaBatchUploadLineItem__c item : this.newRecords) {
            if (String.isNotBlank(item.BatchReference__c)
                && existingByRef.containsKey(item.BatchReference__c)) {
                item.VisaBatchUpload__c = existingByRef.get(item.BatchReference__c).Id;
            }
        }

        doFlagMixedTypeIfNeeded(incomingRefs, existingByRef, typesByRef);
    }

    // One type seen for the ref -> that type. More than one -> TYPE_MIXED. No type
    // information at all (e.g. every item's CardholderType__c was blank) -> null,
    // same as the pre-2026-07-29 behavior when the first child's type was blank.
    private static String resolveVoucherType(Set<String> types) {
        if (types == null || types.isEmpty()) return null;
        return types.size() > 1 ? VisaBatchUploadConstants.TYPE_MIXED : new List<String>(types)[0];
    }

    // Flips an already-existing parent to TYPE_MIXED the moment a chunk arriving in a
    // LATER transaction introduces a second cardholder type under its reference — the
    // block above only sees types within THIS transaction, so a file that chunks type
    // A in one saveRows call and type B in the next (the common case now that the LWC
    // no longer splits by type before chunking) needs this second pass to catch the
    // cross-transaction mix. No-op once a parent is already TYPE_MIXED.
    private static void doFlagMixedTypeIfNeeded(Set<String> incomingRefs,
            Map<String, VisaBatchUpload__c> existingByRef, Map<String, Set<String>> typesByRef) {
        List<VisaBatchUpload__c> parentsToFlip = new List<VisaBatchUpload__c>();
        for (String ref : incomingRefs) {
            VisaBatchUpload__c parent = existingByRef.get(ref);
            Set<String> types = typesByRef.get(ref);
            if (parent == null || types == null || types.isEmpty()
                || parent.VoucherType__c == VisaBatchUploadConstants.TYPE_MIXED) {
                continue;
            }
            Boolean introducesNewType = String.isNotBlank(parent.VoucherType__c)
                && (types.size() > 1 || !types.contains(parent.VoucherType__c));
            if (introducesNewType) {
                parentsToFlip.add(new VisaBatchUpload__c(
                    Id             = parent.Id,
                    VoucherType__c = VisaBatchUploadConstants.TYPE_MIXED
                ));
            }
        }
        if (!parentsToFlip.isEmpty()) {
            DatabaseUtils.updateSObjects(parentsToFlip, true);
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadLineItemTriggerHandlerException extends Exception {}
}
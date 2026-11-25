/**
 * Selector class for VisaBatchUploadLineItem__c records.
 * Follows the interface + getInstance() pattern used across the codebase.
 *
 * PersonAccount queries (e.g. lookup by email for existing-member detection) are
 * handled by AccountSelector.selectPersonAccountsByEmails — not duplicated here.
 *
 * This service can be called by:
 * - VisaCardholderBatch
 * - VisaBatchUploadController
 *
 * Key Features:
 * - Testable via setInstance() mock injection
 * - Queries line items in Existing Member status for finish() alert emails
 * - Aggregate count of pending / failed rows for the controller summary
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see VisaBatchUploadController
 * @see AccountSelector
 *
 * History:
 * 2026-09-07: DigitalAlchemy
 * Added countByStatusForUploadId — VisaCardholderBatch.finish() needs line-item counts across
 * the whole upload, not just the rows one run had in scope, so a reprocess no longer overwrites
 * the parent record's summary with figures describing only the reprocessed rows.
 *
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-08: DigitalAlchemy
 * Added selectById — the CSV upload controller re-queries an inserted row to read
 * the parent lookup stamped by the before-insert trigger (TD §20.5).
 *
 * 2026-07-10: DigitalAlchemy
 * Added selectProcessedByUploadId — finish() stamps the comp-night voucher audit
 * (CompNightVoucherIssued__c / Note / Voucher__c) on Enrolled and Existing Member rows.
 *
 * 2026-07-14: DigitalAlchemy
 * Inactive Member rows (existing members skipped per BG because their MemberStatus is
 * Inactive/Cancelled/Suspended) included in selectExistingMembersByUploadId (alert email,
 * now also selects Status__c) and selectProcessedByUploadId (voucher audit note).
 *
 * 2026-07-29: DigitalAlchemy
 * Added selectDistinctCardholderTypesByUploadId — single-record consolidation means an
 * upload's VoucherType__c may be 'Mixed', so the record-page cap breakdown
 * (VisaBatchUploadController.getUploadSummary) needs the actual type(s) present among
 * the upload's own line items instead of relying on the parent field.
 *
 * 2026-08-05: DigitalAlchemy
 * BG/Jasmine UAT feedback: selectExistingMembersByUploadId (finish()'s existing-member
 * alert email) now returns Inactive Member rows only — active existing members are
 * auto-tagged/tiered/voucher-eligible since 2026-07-10 and no longer need a BG alert.
 * selectProcessedByUploadId is unaffected — active existing members still get the
 * voucher audit note, since they can still receive a comp-night voucher.
 *
 */
public with sharing class VisaBatchUploadLineItemSelector {

    public interface IVisaBatchUploadLineItemSelector {
        List<VisaBatchUploadLineItem__c> selectExistingMembersByUploadId(Id uploadId);
        Integer                         countPendingByUploadId(Id uploadId);
        VisaBatchUploadLineItem__c      selectById(Id itemId);
        List<VisaBatchUploadLineItem__c> selectProcessedByUploadId(Id uploadId);
        Set<String>                     selectDistinctCardholderTypesByUploadId(Id uploadId);
        Map<String, Integer>            countByStatusForUploadId(Id uploadId);
    }

    @TestVisible
    private static IVisaBatchUploadLineItemSelector instance;

    public static IVisaBatchUploadLineItemSelector getInstance() {
        if (instance == null) setInstance(new VisaBatchUploadLineItemSelectorImpl());
        return instance;
    }

    public static void setInstance(IVisaBatchUploadLineItemSelector i) {
        instance = i;
    }

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Returns all Existing Member line items for the given upload (used in finish() alert email).
     */
    public static List<VisaBatchUploadLineItem__c> selectExistingMembersByUploadId(Id uploadId) {
        return getInstance().selectExistingMembersByUploadId(uploadId);
    }

    /**
     * Returns the count of line items in Pending or Failed state for the given upload.
     */
    public static Integer countPendingByUploadId(Id uploadId) {
        return getInstance().countPendingByUploadId(uploadId);
    }

    /**
     * Returns line-item counts keyed by Status__c across the whole upload.
     * Used by VisaCardholderBatch.finish() so the parent record's summary reflects every row
     * in the file rather than only the rows the current run had in scope.
     */
    public static Map<String, Integer> countByStatusForUploadId(Id uploadId) {
        return getInstance().countByStatusForUploadId(uploadId);
    }

    /**
     * Returns one line item with its parent upload lookup.
     */
    public static VisaBatchUploadLineItem__c selectById(Id itemId) {
        return getInstance().selectById(itemId);
    }

    /**
     * Returns all Enrolled and Existing Member line items for the given upload —
     * used by finish() to stamp the comp-night voucher audit fields.
     */
    public static List<VisaBatchUploadLineItem__c> selectProcessedByUploadId(Id uploadId) {
        return getInstance().selectProcessedByUploadId(uploadId);
    }

    /**
     * Returns the distinct CardholderType__c values present among the upload's line
     * items — used by the record-page cap breakdown since VoucherType__c on the parent
     * may be 'Mixed' and no longer identifies which specific types to show a cap tile for.
     */
    public static Set<String> selectDistinctCardholderTypesByUploadId(Id uploadId) {
        return getInstance().selectDistinctCardholderTypesByUploadId(uploadId);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Default live implementation.
     */
    public class VisaBatchUploadLineItemSelectorImpl implements IVisaBatchUploadLineItemSelector {

        public List<VisaBatchUploadLineItem__c> selectExistingMembersByUploadId(Id uploadId) {
            // Inactive Member rows only (2026-08-05, per BG/Jasmine UAT feedback): active
            // existing members (LINE_STATUS_EXISTING_MEMBER) are fully auto-processed —
            // tagged, tier-matched, comp-night voucher issued if eligible — so the alert
            // no longer fires for them; it was going stale ("were not re-enrolled...
            // confirm whether any further action is required") once the 2026-07-10 rework
            // stopped skipping them. Inactive Member rows genuinely get nothing (no tag,
            // no tier match, no voucher) and still need BG's attention.
            return [
                SELECT Id, Email__c, FirstName__c, LastName__c, CardholderType__c, Status__c
                FROM VisaBatchUploadLineItem__c
                WHERE VisaBatchUpload__c = :uploadId
                AND   Status__c = :VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER
            ];
        }

        public Integer countPendingByUploadId(Id uploadId) {
            return [
                SELECT COUNT()
                FROM VisaBatchUploadLineItem__c
                WHERE VisaBatchUpload__c = :uploadId
                AND   Status__c IN (:VisaBatchUploadConstants.LINE_STATUS_PENDING,
                                    :VisaBatchUploadConstants.LINE_STATUS_FAILED)
            ];
        }

        // Line-item counts per status across the WHOLE upload, not just the rows one run
        // happened to process. finish() needs this because a reprocess only ever has the
        // failed/pending rows in scope, so its in-memory tallies describe that run alone.
        public Map<String, Integer> countByStatusForUploadId(Id uploadId) {
            Map<String, Integer> countsByStatus = new Map<String, Integer>();
            if (uploadId == null) return countsByStatus;
            for (AggregateResult ar : [
                SELECT Status__c status, COUNT(Id) total
                FROM VisaBatchUploadLineItem__c
                WHERE VisaBatchUpload__c = :uploadId
                GROUP BY Status__c
            ]) {
                countsByStatus.put((String) ar.get('status'), (Integer) ar.get('total'));
            }
            return countsByStatus;
        }

        public VisaBatchUploadLineItem__c selectById(Id itemId) {
            return [
                SELECT Id, VisaBatchUpload__c
                FROM VisaBatchUploadLineItem__c
                WHERE Id = :itemId
                LIMIT 1
            ];
        }

        public List<VisaBatchUploadLineItem__c> selectProcessedByUploadId(Id uploadId) {
            // Inactive Member rows carry the skip reason on the voucher audit note.
            return [
                SELECT Id, Status__c, IsEligibleForCompStay__c, LoyaltyMember__c,
                       CompNightVoucherIssued__c, CompNightVoucherNote__c, Voucher__c
                FROM VisaBatchUploadLineItem__c
                WHERE VisaBatchUpload__c = :uploadId
                AND   Status__c IN (:VisaBatchUploadConstants.LINE_STATUS_ENROLLED,
                                    :VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER,
                                    :VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER)
            ];
        }

        public Set<String> selectDistinctCardholderTypesByUploadId(Id uploadId) {
            Set<String> types = new Set<String>();
            for (AggregateResult result : [
                SELECT CardholderType__c type
                FROM VisaBatchUploadLineItem__c
                WHERE VisaBatchUpload__c = :uploadId
                GROUP BY CardholderType__c
            ]) {
                String type = (String) result.get('type');
                if (String.isNotBlank(type)) types.add(type);
            }
            return types;
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadLineItemSelectorException extends Exception {}
}
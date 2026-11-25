/**
 * Selector class for VisaBatchUpload__c records.
 * Follows the interface + getInstance() pattern used across the codebase
 * (see AccountSelector, LoyaltyMembershipSelector for reference).
 *
 * This service can be called by:
 * - VisaCardholderBatch
 * - VisaBatchUploadController
 *
 * Key Features:
 * - Fully testable via setInstance() mock injection
 * - selectById for general record loads (all fields)
 * - selectByIdForUpdate for race-condition-safe DML in triggerBatch
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see VisaBatchUploadController
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-08: DigitalAlchemy
 * Added selectByFileChecksum for the CSV direct-upload duplicate-file warning (TD §20.5).
 *
 * 2026-07-24: DigitalAlchemy
 * Added selectByIds for the split-and-suffix consolidated-file upload's combined-alert
 * lookup (VisaBatchUploadCsvController.sendCombinedAlerts pulls both type-halves' parents
 * in one query).
 *
 * 2026-07-29: DigitalAlchemy
 * Removed selectByIds — its only caller, sendCombinedAlerts, was removed in the
 * single-record consolidation (one upload record per file now, no sibling parents to
 * batch-fetch).
 *
 */
public with sharing class VisaBatchUploadSelector {

    public interface IVisaBatchUploadSelector {
        VisaBatchUpload__c          selectById(Id uploadId);
        VisaBatchUpload__c          selectByIdForUpdate(Id uploadId);
        List<VisaBatchUpload__c>    selectByBatchReferences(Set<String> refs);
        List<VisaBatchUpload__c>    selectByFileChecksum(String checksum);
    }

    @TestVisible
    private static IVisaBatchUploadSelector instance;

    public static IVisaBatchUploadSelector getInstance() {
        if (instance == null) setInstance(new VisaBatchUploadSelectorImpl());
        return instance;
    }

    public static void setInstance(IVisaBatchUploadSelector i) {
        instance = i;
    }

    // ─── Public API ──────────────────────────────────────────────────────────

    public static VisaBatchUpload__c selectById(Id uploadId) {
        return getInstance().selectById(uploadId);
    }

    public static VisaBatchUpload__c selectByIdForUpdate(Id uploadId) {
        return getInstance().selectByIdForUpdate(uploadId);
    }

    public static List<VisaBatchUpload__c> selectByBatchReferences(Set<String> refs) {
        return getInstance().selectByBatchReferences(refs);
    }

    public static List<VisaBatchUpload__c> selectByFileChecksum(String checksum) {
        return getInstance().selectByFileChecksum(checksum);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Default live implementation.
     */
    public class VisaBatchUploadSelectorImpl implements IVisaBatchUploadSelector {

        public VisaBatchUpload__c selectById(Id uploadId) {
            return [
                SELECT Id, Name, Status__c, VoucherType__c, TotalRows__c,
                       EnrolledCount__c, ExistingMemberCount__c, FailedCount__c,
                       UploadedDate__c, BatchReference__c, BatchJobId__c, ProcessedBy__c
                FROM VisaBatchUpload__c
                WHERE Id = :uploadId
                LIMIT 1
            ];
        }

        public VisaBatchUpload__c selectByIdForUpdate(Id uploadId) {
            return [
                SELECT Id, Status__c
                FROM VisaBatchUpload__c
                WHERE Id = :uploadId
                FOR UPDATE
            ];
        }

        public List<VisaBatchUpload__c> selectByBatchReferences(Set<String> refs) {
            return [
                SELECT Id, BatchReference__c, VoucherType__c
                FROM VisaBatchUpload__c
                WHERE BatchReference__c IN :refs
            ];
        }

        public List<VisaBatchUpload__c> selectByFileChecksum(String checksum) {
            return [
                SELECT Id, Name, BatchReference__c, Status__c, UploadedDate__c
                FROM VisaBatchUpload__c
                WHERE FileChecksum__c = :checksum
                ORDER BY UploadedDate__c DESC
                LIMIT 5
            ];
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadSelectorException extends Exception {}
}
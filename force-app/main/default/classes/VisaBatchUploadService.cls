/**
 * Guard-and-launch service for the Visa cardholder batch (TD §20.2).
 * Single home for the checks and stamping that must run before VisaCardholderBatch
 * is enqueued, so every launch path — the Process Batch quick action and the CSV
 * direct-upload auto-start — enforces identical guards. Two divergent launch paths
 * is how double-processing incidents happen; do not launch the batch anywhere else.
 *
 * This service can be called by:
 * - VisaBatchUploadController (Process Batch quick action)
 * - VisaBatchUploadCsvController (CSV direct upload auto-start)
 *
 * Key Features:
 * - FOR UPDATE lock on the upload record (same-record double-trigger guard)
 * - Status-machine guards (Processing / Complete rejected)
 * - Cross-upload guard: only one VisaCardholderBatch run in flight org-wide
 * - Stamps Status__c = Processing, ProcessedBy__c, BatchJobId__c
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see VisaBatchUploadController
 * @see VisaBatchUploadCsvController
 * @see AsyncApexJobSelector
 *
 * History:
 * 2026-07-08: DigitalAlchemy
 * Initial version — logic extracted verbatim from VisaBatchUploadController.triggerBatch
 * (TD §20.2) ahead of the CSV direct-upload auto-start (TD §20.5). Error strings and
 * the chunk size moved to VisaBatchUploadConstants.
 *
 * 2026-07-24: DigitalAlchemy
 * Added a suppressAlert overload so the split-and-suffix consolidated-file upload can
 * launch each type-specific batch without its own finish()-time alert email — the LWC
 * sends one combined alert per kind after both batches complete.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation, reversing the 2026-07-24 split-and-suffix design: a
 * mixed-type file now runs as one VisaCardholderBatch execution, so suppressAlert no
 * longer has a caller — removed the overload, startBatch(uploadId) is the only entry
 * point again.
 *
 */
public with sharing class VisaBatchUploadService {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Runs every launch guard and, when all pass, enqueues VisaCardholderBatch for
     * the given upload. Throws VisaBatchUploadServiceException when a guard rejects.
     *
     * @param uploadId Id of the VisaBatchUpload__c to process
     * @return the AsyncApexJob Id of the enqueued batch
     * @throws VisaBatchUploadServiceException when the upload is already Processing or
     *         Complete, or another VisaCardholderBatch run is in flight org-wide
     */
    public static Id startBatch(Id uploadId) {
        if (uploadId == null) {
            throw new VisaBatchUploadServiceException('uploadId is required.');
        }

        // FOR UPDATE lock prevents two concurrent launches of the same upload
        VisaBatchUpload__c upload = VisaBatchUploadSelector.selectByIdForUpdate(uploadId);

        if (upload.Status__c == VisaBatchUploadConstants.STATUS_PROCESSING) {
            throw new VisaBatchUploadServiceException(VisaBatchUploadConstants.ERROR_ALREADY_PROCESSING);
        }
        if (upload.Status__c == VisaBatchUploadConstants.STATUS_COMPLETE) {
            throw new VisaBatchUploadServiceException(VisaBatchUploadConstants.ERROR_ALREADY_COMPLETE);
        }

        // Cross-upload guard: only one VisaCardholderBatch run may be in flight at a
        // time. Two concurrent runs with overlapping cardholders could both miss the
        // existing-member check and enroll (and voucher) the same guest twice.
        if (AsyncApexJobSelector.countInFlightBatchJobs(VisaBatchUploadConstants.BATCH_CLASS_NAME) > 0) {
            throw new VisaBatchUploadServiceException(VisaBatchUploadConstants.ERROR_BATCH_ALREADY_RUNNING);
        }

        upload.Status__c      = VisaBatchUploadConstants.STATUS_PROCESSING;
        upload.ProcessedBy__c = UserInfo.getUserId();
        DatabaseUtils.updateSObjects(new List<VisaBatchUpload__c>{ upload }, true);

        Id jobId = Database.executeBatch(
            new VisaCardholderBatch(uploadId),
            VisaBatchUploadConstants.BATCH_CHUNK_SIZE
        );

        DatabaseUtils.updateSObjects(
            new List<VisaBatchUpload__c>{
                new VisaBatchUpload__c(Id = uploadId, BatchJobId__c = jobId)
            },
            true
        );

        return jobId;
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadServiceException extends Exception {}
}
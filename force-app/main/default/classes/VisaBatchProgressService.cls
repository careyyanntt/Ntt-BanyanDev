/**
 * Reports how far a VISA cardholder batch has progressed, and roughly how much longer it needs.
 * Turns the raw AsyncApexJob chunk counters into something a screen can render, so a user who
 * uploaded a large file can see movement instead of an unchanging "Pending".
 *
 * Exists because the only question the org could previously ask was whether a batch was running
 * (AsyncApexJobSelector.countInFlightBatchJobs, the single-run concurrency guard). That is enough
 * to refuse a second upload but tells the person who was refused nothing about how long to wait —
 * which is exactly how VBU-0029 came to sit untouched while its owner believed it was stuck.
 *
 * This service can be called by:
 * - VisaBatchUploadController (record page progress, pre-upload in-flight check)
 * - VisaBatchUploadCsvController (pre-upload in-flight check)
 *
 * Key Features:
 * - describeInFlight: what is running right now across the whole org, if anything
 * - describeForJob: how one specific upload's batch is doing, by its stored BatchJobId__c
 *
 * Deliberately reports no time estimate. An earlier version extrapolated remaining minutes from
 * elapsed time per completed chunk, but chunks are nowhere near uniform (a chunk of five new
 * enrolments costs far more than five existing-member rows), so the figure swung widely early in
 * a run when it is most looked at. Progress counts are exact and need no caveat; a wrong estimate
 * is worse than none, because people plan around it.
 *
 * @group VisaPartnership
 * @see AsyncApexJobSelector
 * @see VisaBatchUploadController
 *
 * History:
 * 2026-10-12: DigitalAlchemy
 * Initial version. Built after a 3,188-row upload took 25 minutes and a second upload submitted
 * during that window was correctly refused by the concurrency guard but left looking stuck. The
 * underlying cause was the batch chunk size dropping from 20 to 5 on 2026-08-24 to clear a
 * governor-limit crash, which lengthened large runs roughly fourfold and widened the window in
 * which back-to-back uploads collide.
 *
 */
public with sharing class VisaBatchProgressService {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Describes the VISA cardholder batch currently in flight, if any.
     * Used before an upload begins, so the screen can say "one is already running, about N
     * minutes left" rather than letting someone parse a file only to be refused at the end.
     *
     * @return progress for the running batch; isRunning = false when nothing is in flight
     */
    public static BatchProgress describeInFlight() {
        return toProgress(
            AsyncApexJobSelector.selectInFlightBatchJob(VisaBatchUploadConstants.BATCH_CLASS_NAME)
        );
    }

    /**
     * Describes one upload's own batch, identified by the job id stamped on the upload record.
     * A blank jobId means the batch was never launched — the state VBU-0029 was left in — so it
     * is reported as not running with nothing processed, rather than treated as an error.
     *
     * Takes a String rather than an Id because BatchJobId__c is a Text(18) field that is
     * editable on the record page, so its contents are not guaranteed to be a valid id. An
     * unparseable value is treated the same as a blank one: nothing to report. Accepting an Id
     * here would instead throw System.StringException and surface a failure to the user for a
     * field they can mistype.
     *
     * @param jobId value of VisaBatchUpload__c.BatchJobId__c; may be null, blank or malformed
     * @return progress for that job; isRunning = false when absent, finished, or never started
     */
    public static BatchProgress describeForJob(String jobId) {
        if (String.isBlank(jobId)) return new BatchProgress();

        Id parsedJobId;
        try {
            parsedJobId = Id.valueOf(jobId.trim());
        } catch (System.StringException invalidId) {
            return new BatchProgress();
        }
        return toProgress(AsyncApexJobSelector.selectBatchJobById(parsedJobId));
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Maps a job row onto the view model, computing the derived figures once so callers and
    // tests agree on them. A null job is a normal outcome, not a failure: nothing running.
    @TestVisible
    private static BatchProgress toProgress(AsyncApexJob job) {
        BatchProgress progress = new BatchProgress();
        if (job == null) return progress;

        progress.jobId          = job.Id;
        progress.status         = job.Status;
        progress.itemsProcessed = job.JobItemsProcessed == null ? 0 : job.JobItemsProcessed;
        progress.totalItems     = job.TotalJobItems == null ? 0 : job.TotalJobItems;
        progress.errorCount     = job.NumberOfErrors == null ? 0 : job.NumberOfErrors;
        progress.isRunning      = AsyncApexJobConstants.IN_FLIGHT_STATUSES.contains(job.Status);

        // TotalJobItems stays 0 between a batch being queued and start()'s query being chunked.
        // Reporting 0% there would be wrong rather than merely early, so the flag lets the UI
        // say "preparing" instead of drawing an empty bar that looks like a stalled run.
        progress.isPreparing = progress.isRunning && progress.totalItems == 0;

        if (progress.totalItems > 0) {
            progress.percentComplete = (Integer) Math.floor(
                (Decimal.valueOf(progress.itemsProcessed) / progress.totalItems) * 100
            );
        }

        return progress;
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * View model for a batch's progress. Every field is populated for a running job; a job that
     * is absent or finished returns the default instance, which reads as "nothing running".
     */
    public class BatchProgress {
        /** The AsyncApexJob being described; null when nothing is running */
        @AuraEnabled public Id      jobId;
        /** Raw AsyncApexJob status (Queued, Preparing, Processing, Completed, Failed, Aborted) */
        @AuraEnabled public String  status;
        /** True while the job is in a non-terminal status */
        @AuraEnabled public Boolean isRunning = false;
        /** True while the job is running but has not yet reported a chunk total */
        @AuraEnabled public Boolean isPreparing = false;
        /** Chunks completed so far */
        @AuraEnabled public Integer itemsProcessed = 0;
        /** Total chunks for the run; 0 until the batch has been chunked */
        @AuraEnabled public Integer totalItems = 0;
        /** Completed chunks as a whole percentage; 0 while totalItems is unknown */
        @AuraEnabled public Integer percentComplete = 0;
        /** Chunks that failed; non-zero does not stop the run */
        @AuraEnabled public Integer errorCount = 0;
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchProgressServiceException extends Exception {}
}
/**
 * Selector for AsyncApexJob queries.
 * Centralises all SOQL against AsyncApexJob and exposes an interface so tests can
 * mock in-flight job counts (AsyncApexJob rows cannot be inserted in test context).
 *
 * This service can be called by:
 * - VisaBatchUploadController (single-run batch concurrency guard)
 *
 * Key Features:
 * - Interface + getInstance()/setInstance() factory for test mocking
 * - countInFlightBatchJobs: counts non-terminal batch jobs for an Apex class
 *
 * @group Utilities
 * @see AsyncApexJobConstants
 * @see VisaBatchUploadController
 *
 * History:
 * 2026-07-03: DigitalAlchemy
 * Initial version — added for the VisaCardholderBatch single-run concurrency guard.
 *
 * 2026-07-10: DigitalAlchemy
 * Added selectBatchJobById — the nightly maintenance batches (VoucherExpirationBatch,
 * VisaTagRemovalBatch) read their own job outcome in finish() to send a failure alert.
 *
 * 2026-10-12: DigitalAlchemy
 * Added selectInFlightBatchJob, and CreatedDate/CompletedDate to selectBatchJobById, so the
 * VISA upload screens can show how far a running batch has got and roughly how long is left.
 * Previously the only question the org could ask was "is one running?", which told a user who
 * had just been refused nothing about how long to wait.
 *
 */
public with sharing class AsyncApexJobSelector {

    public interface IAsyncApexJobSelector {
        Integer countInFlightBatchJobs(String apexClassName);
        AsyncApexJob selectBatchJobById(Id jobId);
        AsyncApexJob selectInFlightBatchJob(String apexClassName);
    }

    @TestVisible
    private static IAsyncApexJobSelector instance;

    public static IAsyncApexJobSelector getInstance() {
        if (AsyncApexJobSelector.instance == null) setInstance(new AsyncApexJobSelectorImpl());
        return AsyncApexJobSelector.instance;
    }

    public static void setInstance(IAsyncApexJobSelector thisInstance) {
        AsyncApexJobSelector.instance = thisInstance;
    }

    // Counts batch jobs for the given Apex class that have not reached a terminal status.
    public static Integer countInFlightBatchJobs(String apexClassName) {
        return getInstance().countInFlightBatchJobs(apexClassName);
    }

    // Loads one batch job's outcome fields — used by the nightly maintenance batches'
    // finish() failure alert (added 2026-07-10). Returns null when not found.
    public static AsyncApexJob selectBatchJobById(Id jobId) {
        return getInstance().selectBatchJobById(jobId);
    }

    // Returns the in-flight batch job for the given Apex class, with the fields needed to
    // report progress, or null when nothing is running. Counterpart to countInFlightBatchJobs:
    // that answers "may I start?", this answers "what is already running, and how far along?".
    public static AsyncApexJob selectInFlightBatchJob(String apexClassName) {
        return getInstance().selectInFlightBatchJob(apexClassName);
    }

    public class AsyncApexJobSelectorImpl implements IAsyncApexJobSelector {
        public Integer countInFlightBatchJobs(String apexClassName) {
            return [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE JobType = :AsyncApexJobConstants.JOB_TYPE_BATCH
                AND   ApexClass.Name = :apexClassName
                AND   Status IN :AsyncApexJobConstants.IN_FLIGHT_STATUSES
            ];
        }

        public AsyncApexJob selectBatchJobById(Id jobId) {
            List<AsyncApexJob> jobs = [
                SELECT Id, Status, ExtendedStatus, NumberOfErrors, JobItemsProcessed, TotalJobItems,
                       CreatedDate, CompletedDate
                FROM AsyncApexJob
                WHERE Id = :jobId
                LIMIT 1
            ];
            return jobs.isEmpty() ? null : jobs[0];
        }

        // JobType is filtered to BatchApex deliberately: every batch run also produces a
        // BatchApexWorker row carrying the same counts, so without this filter a single run
        // looks like two and the newest-first ordering could return either one.
        // CreatedDate is selected because the elapsed time it gives is what makes a remaining
        // estimate possible at all — AsyncApexJob exposes no duration or ETA of its own.
        public AsyncApexJob selectInFlightBatchJob(String apexClassName) {
            List<AsyncApexJob> jobs = [
                SELECT Id, Status, ExtendedStatus, NumberOfErrors, JobItemsProcessed, TotalJobItems,
                       CreatedDate, CompletedDate
                FROM AsyncApexJob
                WHERE JobType = :AsyncApexJobConstants.JOB_TYPE_BATCH
                AND   ApexClass.Name = :apexClassName
                AND   Status IN :AsyncApexJobConstants.IN_FLIGHT_STATUSES
                ORDER BY CreatedDate DESC
                LIMIT 1
            ];
            return jobs.isEmpty() ? null : jobs[0];
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class AsyncApexJobSelectorException extends Exception {}
}
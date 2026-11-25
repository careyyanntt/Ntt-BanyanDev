/**
 * Compile-time constants for AsyncApexJob queries.
 * Centralises job type and status picklist values so batch-concurrency guards
 * do not scatter magic strings across controllers and services.
 *
 * This service can be called by:
 * - AsyncApexJobSelector
 * - VisaBatchUploadController
 *
 * Key Features:
 * - JobType values used in guard queries
 * - In-flight status set (Holding/Queued/Preparing/Processing)
 *
 * @group Utilities
 * @see AsyncApexJobSelector
 *
 * History:
 * 2026-07-03: DigitalAlchemy
 * Initial version — added for the VisaCardholderBatch single-run concurrency guard.
 *
 */
public with sharing class AsyncApexJobConstants {

    // ─── Job Types ────────────────────────────────────────────────────────────
    public static final String JOB_TYPE_BATCH = 'BatchApex';

    // ─── Statuses ─────────────────────────────────────────────────────────────
    public static final String STATUS_HOLDING    = 'Holding';
    public static final String STATUS_QUEUED     = 'Queued';
    public static final String STATUS_PREPARING  = 'Preparing';
    public static final String STATUS_PROCESSING = 'Processing';
    public static final String STATUS_ABORTED    = 'Aborted';
    public static final String STATUS_COMPLETED  = 'Completed';
    public static final String STATUS_FAILED     = 'Failed';

    // Statuses that mean a job is still in flight (not yet terminal).
    public static final Set<String> IN_FLIGHT_STATUSES = new Set<String>{
        STATUS_HOLDING, STATUS_QUEUED, STATUS_PREPARING, STATUS_PROCESSING
    };

    // ─── Exception ───────────────────────────────────────────────────────────

    public class AsyncApexJobConstantsException extends Exception {}
}
/**
 * Single scheduled entry point for the nightly loyalty maintenance batches.
 * Fans out each batch as an INDEPENDENT AsyncApexJob so a failure in one can never
 * starve or roll back the other — consolidating the operational surface (one cron
 * job to maintain) without coupling the jobs themselves.
 *
 * This service can be called by:
 * - Salesforce Scheduler (the ONLY scheduled entry — the batches no longer
 *   implement Schedulable; ad-hoc reruns go via Database.executeBatch directly)
 *
 * Key Features:
 * - Per-job kill switch via BatchJobSetting__c (fail-safe: unseeded = run;
 *   tick Disable to stop) — also enforced inside each batch for manual runs
 * - Per-job try/catch: an enqueue failure of one batch never blocks the next
 * - Adding a future nightly sweep is one entry in the jobs list below
 *
 * @group Utilities
 * @see VoucherExpirationBatch
 * @see VisaTagRemovalBatch
 * @see BatchJobSetting__c
 *
 * History:
 * 2026-07-10: DigitalAlchemy
 * Initial version — consolidates the VoucherExpirationBatch and VisaTagRemovalBatch
 * schedules into one daily job with per-batch kill switches and failure isolation.
 *
 */
public without sharing class LoyaltyDailyMaintenanceScheduler implements Schedulable {

    // ─── Public API ──────────────────────────────────────────────────────────

    // Enqueues every enabled maintenance batch, each isolated in its own try/catch
    // so one failing enqueue cannot block the others.
    public void execute(SchedulableContext sc) {
        BatchJobSetting__c setting = BatchJobSetting__c.getInstance();

        enqueue(new VoucherExpirationBatch(), 'VoucherExpirationBatch',
            setting != null && setting.DisableVoucherExpiration__c == true);
        enqueue(new VisaTagRemovalBatch(), 'VisaTagRemovalBatch',
            setting != null && setting.DisableVisaTagRemoval__c == true);
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Enqueues one batch unless its kill switch is on; failures are logged and
    // swallowed so the remaining jobs still launch.
    private static void enqueue(Database.Batchable<SObject> batchJob, String jobLabel, Boolean isDisabled) {
        if (isDisabled) {
            System.debug(LoggingLevel.WARN,
                'LoyaltyDailyMaintenanceScheduler: ' + jobLabel + ' skipped — kill switch on (BatchJobSetting__c).');
            return;
        }
        try {
            Database.executeBatch(batchJob);
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'LoyaltyDailyMaintenanceScheduler: failed to enqueue ' + jobLabel + ' — ' + ex.getMessage());
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class LoyaltyDailyMaintenanceSchedulerException extends Exception {}
}
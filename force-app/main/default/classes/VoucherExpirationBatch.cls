/**
 * Nightly batch job that automatically expires vouchers past their ExpirationDate.
 * Queries all Vouchers with Status 'Issued' or 'Reserved' whose ExpirationDate is
 * before today and sets their Status to 'Expired'.
 *
 * This service can be called by:
 * - LoyaltyDailyMaintenanceScheduler (the single nightly cron entry)
 * - Anonymous Apex (for one-off manual runs: Database.executeBatch(new VoucherExpirationBatch()))
 *
 * Key Features:
 * - Targets Issued and Reserved vouchers past their ExpirationDate
 * - Partial-success DML (allOrNone = false) to prevent a single bad record
 *   from failing an entire batch chunk
 * - Kill switch: BatchJobSetting__c.DisableVoucherExpiration__c — read at enqueue
 *   time; when on, every chunk no-ops (manual runs respect it too)
 * - finish() emails the BG recipients when any chunk finished with errors
 *
 * @group Voucher
 * @see VoucherSelector
 * @see LoyaltyDailyMaintenanceScheduler
 * @see VisaBatchUploadNotificationUtils
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-06-30: DigitalAlchemy
 * Replaced Database.update with DatabaseUtils.updateSObjects for centralised DML handling.
 * Added success/error logging via SObjectDmlResults.
 *
 * 2026-07-10: DigitalAlchemy
 * Scheduling consolidated into LoyaltyDailyMaintenanceScheduler: dropped the Schedulable
 * interface (single scheduling surface, no accidental double-scheduling). Added the
 * BatchJobSetting__c kill switch and the finish() failure alert email.
 *
 */
// without sharing: system-level nightly batch must process all eligible vouchers regardless of record ownership or sharing context.
public without sharing class VoucherExpirationBatch implements Database.Batchable<SObject> {

    // ─── Public API ──────────────────────────────────────────────────────────

    // Kill switch snapshot — read once when the job is enqueued (constructor runs in
    // the scheduler's transaction) and serialized into every execute() chunk.
    private Boolean isDisabled;

    public VoucherExpirationBatch() {
        BatchJobSetting__c setting = BatchJobSetting__c.getInstance();
        this.isDisabled = setting != null && setting.DisableVoucherExpiration__c == true;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return VoucherSelector.selectVouchersForExpiration();
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        if (this.isDisabled) {
            System.debug(LoggingLevel.WARN, 'VoucherExpirationBatch: kill switch on (BatchJobSetting__c.DisableVoucherExpiration__c) — chunk skipped.');
            return;
        }
        expireVouchers((List<Voucher>) scope);
    }

    public void finish(Database.BatchableContext bc) {
        // Alerts BG when any chunk failed — partial-success row errors are logged in
        // execute(); this catches whole-chunk failures (unhandled exceptions).
        VisaBatchUploadNotificationUtils.sendBatchFailureAlert(bc.getJobId(), 'VoucherExpirationBatch');
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    @TestVisible
    private void expireVouchers(List<Voucher> vouchers) {
        markExpired(vouchers);
        DatabaseUtils.SObjectDmlResults dmlResults = DatabaseUtils.updateSObjects(vouchers, false);
        System.debug(LoggingLevel.INFO, 'VoucherExpirationBatch: successfully expired ' + dmlResults.listSObjectsSuccess.size() + ' voucher(s).');
        if (!dmlResults.mapSObjectsFailureWithErrors.isEmpty()) {
            for (SObject failed : dmlResults.mapSObjectsFailureWithErrors.keySet()) {
                for (Database.Error err : dmlResults.mapSObjectsFailureWithErrors.get(failed)) {
                    System.debug(LoggingLevel.ERROR, 'VoucherExpirationBatch: failed to expire Voucher Id=' + failed.get('Id') + ' — ' + err.getStatusCode() + ': ' + err.getMessage());
                }
            }
        }
    }

    @TestVisible
    private static void markExpired(List<Voucher> vouchers) {
        for (Voucher v : vouchers) {
            v.Status = VoucherConstants.STATUS_EXPIRED;
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VoucherExpirationBatchException extends Exception {}
}
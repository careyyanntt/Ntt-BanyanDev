/**
 * One-time batch: backfills VoucherCodeUnique__c from VoucherCode for existing Voucher
 * records, so the new database-level uniqueness backstop covers records that predate
 * the permanent voucher-code-duplication fix.
 *
 * This service can be called by:
 * - PROD release runbook (docs/td/voucher-issuance-technical-design.md Section 9.3)
 * - Anonymous Apex (manual runs: Database.executeBatch(new VoucherCodeUniqueBackfillBatch()))
 *
 * Key Features:
 * - Scopes only records with VoucherCode populated and VoucherCodeUnique__c still blank
 *   (idempotent — safe to re-run, already-backfilled records fall out of scope)
 * - Partial-success DML via DatabaseUtils; per-record failures logged — a failure here
 *   means a raw VoucherCode duplicate still exists and must be remediated first via
 *   scripts/remediate_duplicate_voucher_codes.apex before re-running this batch
 *
 * @group Voucher
 * @see VoucherCodeUnique__c
 * @see VoucherTriggerHandler
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version — introduced as part of the permanent fix for the duplicate-voucher-code
 * defect (docs/td/voucher-issuance-technical-design.md).
 *
 */
// without sharing: system-level backfill must process all Voucher records regardless of
// record ownership or sharing context, mirroring VoucherExpirationBatch.
public without sharing class VoucherCodeUniqueBackfillBatch implements Database.Batchable<SObject>, Database.Stateful {

    // ─── Public API ──────────────────────────────────────────────────────────

    public Integer recordsSucceeded = 0;
    public Integer recordsFailed = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, VoucherCode
            FROM Voucher
            WHERE VoucherCode != null
            AND VoucherCodeUnique__c = null
        ]);
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        backfill((List<Voucher>) scope);
    }

    public void finish(Database.BatchableContext bc) {
        System.debug(LoggingLevel.INFO, 'VoucherCodeUniqueBackfillBatch complete. Succeeded: ' + recordsSucceeded + ', Failed: ' + recordsFailed);
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    @TestVisible
    private void backfill(List<Voucher> vouchers) {
        for (Voucher v : vouchers) {
            v.VoucherCodeUnique__c = v.VoucherCode;
        }
        DatabaseUtils.SObjectDmlResults dmlResults = DatabaseUtils.updateSObjects(vouchers, false);
        recordsSucceeded += dmlResults.listSObjectsSuccess.size();
        recordsFailed += dmlResults.mapSObjectsFailureWithErrors.size();
        if (!dmlResults.mapSObjectsFailureWithErrors.isEmpty()) {
            for (SObject failed : dmlResults.mapSObjectsFailureWithErrors.keySet()) {
                for (Database.Error err : dmlResults.mapSObjectsFailureWithErrors.get(failed)) {
                    System.debug(LoggingLevel.ERROR, 'VoucherCodeUniqueBackfillBatch: failed to backfill Voucher Id=' + failed.get('Id') +
                        ' — ' + err.getStatusCode() + ': ' + err.getMessage() +
                        '. A DUPLICATE_VALUE error here means a raw VoucherCode duplicate still exists — run scripts/remediate_duplicate_voucher_codes.apex first.');
                }
            }
        }
    }
}
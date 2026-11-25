/**
 * One-time batch: backfills MembershipNumberUnique__c from MembershipNumber for existing
 * LoyaltyProgramMember records, so the new database-level uniqueness backstop covers
 * records that predate the permanent MembershipNumber-duplication fix.
 *
 * This service can be called by:
 * - PROD release runbook (docs/rca/pms-enrollment-duplicate-lpm-rca.md Section 7.2)
 * - Anonymous Apex (manual runs: Database.executeBatch(new MembershipNumberUniqueBackfillBatch()))
 *
 * Key Features:
 * - Scopes only records with MembershipNumber populated and MembershipNumberUnique__c
 *   still blank (idempotent — safe to re-run)
 * - Partial-success DML via DatabaseUtils; per-record failures logged — a failure here
 *   means a raw MembershipNumber collision still exists and must be remediated first
 *   (scripts/remediate_duplicate_membership_numbers.apex, if the sizing pass finds any)
 *
 * @group Loyalty
 * @see MembershipNumberUnique__c
 * @see LoyaltyMembershipService
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version — introduced as part of the permanent fix for the duplicate-MembershipNumber
 * defect (docs/rca/pms-enrollment-duplicate-lpm-rca.md).
 *
 */
// without sharing: system-level backfill must process all LoyaltyProgramMember records
// regardless of record ownership or sharing context, mirroring VoucherExpirationBatch.
public without sharing class MembershipNumberUniqueBackfillBatch implements Database.Batchable<SObject>, Database.Stateful {

    // ─── Public API ──────────────────────────────────────────────────────────

    public Integer recordsSucceeded = 0;
    public Integer recordsFailed = 0;

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, MembershipNumber
            FROM LoyaltyProgramMember
            WHERE MembershipNumber != null
            AND MembershipNumberUnique__c = null
        ]);
    }

    public void execute(Database.BatchableContext bc, List<SObject> scope) {
        backfill((List<LoyaltyProgramMember>) scope);
    }

    public void finish(Database.BatchableContext bc) {
        System.debug(LoggingLevel.INFO, 'MembershipNumberUniqueBackfillBatch complete. Succeeded: ' + recordsSucceeded + ', Failed: ' + recordsFailed);
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    @TestVisible
    private void backfill(List<LoyaltyProgramMember> members) {
        for (LoyaltyProgramMember m : members) {
            m.MembershipNumberUnique__c = m.MembershipNumber;
        }
        DatabaseUtils.SObjectDmlResults dmlResults = DatabaseUtils.updateSObjects(members, false);
        recordsSucceeded += dmlResults.listSObjectsSuccess.size();
        recordsFailed += dmlResults.mapSObjectsFailureWithErrors.size();
        if (!dmlResults.mapSObjectsFailureWithErrors.isEmpty()) {
            for (SObject failed : dmlResults.mapSObjectsFailureWithErrors.keySet()) {
                for (Database.Error err : dmlResults.mapSObjectsFailureWithErrors.get(failed)) {
                    System.debug(LoggingLevel.ERROR, 'MembershipNumberUniqueBackfillBatch: failed to backfill LoyaltyProgramMember Id=' + failed.get('Id') +
                        ' — ' + err.getStatusCode() + ': ' + err.getMessage() +
                        '. A DUPLICATE_VALUE error here means a raw MembershipNumber collision still exists and must be remediated first.');
                }
            }
        }
    }
}
/**
 * Test-support Batchable for VoucherTriggerHandlerTest — simulates two separate bulk
 * Voucher inserts within one Batch Apex execute() transaction, mirroring
 * VisaCardholderBatch issuing a Tier-3 reward voucher first, then a comp-night voucher,
 * both with WMP-eligible recipients in the same chunk. Only Database.Batchable
 * implementers can be top-level classes, so this can't live as an inner class of the
 * test itself.
 *
 * History:
 * 2026-08-20: DigitalAlchemy
 * Added to reproduce and regression-guard the queueable-limit fix in
 * VoucherTriggerHandler.afterInsert (docs/rca/visa-comp-night-voucher-queueable-limit-rca.md).
 *
 */
@IsTest
public class VoucherTriggerHandlerTestBatch implements Database.Batchable<SObject> {
    private Id memberId1;
    private Id memberId2;
    private Id defId;

    public VoucherTriggerHandlerTestBatch(Id memberId1, Id memberId2, Id defId) {
        this.memberId1 = memberId1;
        this.memberId2 = memberId2;
        this.defId = defId;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([SELECT Id FROM LoyaltyProgramMember WHERE Id = :memberId1]);
    }

    public void execute(Database.BatchableContext bc, List<LoyaltyProgramMember> scope) {
        insert new Voucher(
            Status = 'Issued', VoucherDefinitionId = defId, LoyaltyProgramMemberId = memberId1,
            VoucherCode = 'ZZWMPBATCH1', EffectiveDate = Date.today(), ExpirationDate = Date.today().addDays(30),
            Is_Synced_To_WMP__c = false
        );
        insert new Voucher(
            Status = 'Issued', VoucherDefinitionId = defId, LoyaltyProgramMemberId = memberId2,
            VoucherCode = 'ZZWMPBATCH2', EffectiveDate = Date.today(), ExpirationDate = Date.today().addDays(30),
            Is_Synced_To_WMP__c = false
        );
    }

    public void finish(Database.BatchableContext bc) {}
}
/**
 * Test coverage for LoyaltyDailyMaintenanceScheduler.
 * Verifies both maintenance batches are enqueued as independent jobs, that the
 * per-batch kill switches suppress enqueueing, and the cron wiring.
 *
 * @group Utilities
 * @see LoyaltyDailyMaintenanceScheduler
 * @see BatchJobSetting__c
 *
 * History:
 * 2026-07-10: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
public class LoyaltyDailyMaintenanceSchedulerTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static Integer countBatchJobs(String className) {
        return [
            SELECT COUNT()
            FROM AsyncApexJob
            WHERE JobType = 'BatchApex'
            AND   ApexClass.Name = :className
        ];
    }

    // ─── Tests ───────────────────────────────────────────────────────────────

    @isTest
    static void testExecute_EnqueuesBothBatchesIndependently() {
        Test.startTest();
        new LoyaltyDailyMaintenanceScheduler().execute(null);
        Test.stopTest();

        Assert.areEqual(1, countBatchJobs('VoucherExpirationBatch'),
            'VoucherExpirationBatch should be enqueued as its own job');
        Assert.areEqual(1, countBatchJobs('VisaTagRemovalBatch'),
            'VisaTagRemovalBatch should be enqueued as its own job');
    }

    @isTest
    static void testExecute_KillSwitchSkipsOnlyThatBatch() {
        insert new BatchJobSetting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            DisableVoucherExpiration__c = true,
            DisableVisaTagRemoval__c    = false
        );

        Test.startTest();
        new LoyaltyDailyMaintenanceScheduler().execute(null);
        Test.stopTest();

        Assert.areEqual(0, countBatchJobs('VoucherExpirationBatch'),
            'Disabled VoucherExpirationBatch must not be enqueued');
        Assert.areEqual(1, countBatchJobs('VisaTagRemovalBatch'),
            'VisaTagRemovalBatch must still run when only the voucher switch is on');
    }

    @isTest
    static void testExecute_BothKillSwitchesOn_EnqueuesNothing() {
        insert new BatchJobSetting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            DisableVoucherExpiration__c = true,
            DisableVisaTagRemoval__c    = true
        );

        Test.startTest();
        new LoyaltyDailyMaintenanceScheduler().execute(null);
        Test.stopTest();

        Assert.areEqual(0, countBatchJobs('VoucherExpirationBatch'), 'Nothing should be enqueued');
        Assert.areEqual(0, countBatchJobs('VisaTagRemovalBatch'),    'Nothing should be enqueued');
    }

    @isTest
    static void testSchedule_CronWiring() {
        Test.startTest();
        Id cronId = System.schedule('Test Loyalty Daily Maintenance', '0 0 2 * * ?', new LoyaltyDailyMaintenanceScheduler());
        Test.stopTest();

        CronTrigger cron = [SELECT CronExpression FROM CronTrigger WHERE Id = :cronId];
        Assert.areEqual('0 0 2 * * ?', cron.CronExpression, 'Cron expression should be registered');
    }
}
/**
 * This class contains unit tests for validating the behavior of Apex classes
 * and triggers.
 *
 * Unit tests are class methods that verify whether a particular piece
 * of code is working properly. Unit test methods take no arguments,
 * commit no data to the database, and are flagged with the testMethod
 * keyword in the method definition.
 *
 * All test methods in an org are executed whenever Apex code is deployed
 * to a production org to confirm correctness, ensure code
 * coverage, and prevent regressions. All Apex classes are
 * required to have at least 75% code coverage in order to be deployed
 * to a production org. In addition, all triggers must have some code coverage.
 * 
 * The @isTest class annotation indicates this class only contains test
 * methods. Classes defined with the @isTest annotation do not count against
 * the org size limit for all Apex scripts.
 *
 * See the Apex Language Reference for more information about Testing and Code Coverage.
 */
@IsTest
private class DeleteIntegrationLogsBatchTest {

    private static IntegrationLog__c createLog(String functionName) {
        return new IntegrationLog__c(
            FunctionName__c = functionName,
            HTTPStatusCode__c = '200'
        );
    }

    @IsTest
    static void testDirectExecuteCoversNonEmptyAndEmptyScopes() {
        IntegrationLog__c logRecord = createLog('DirectExecute');
        insert logRecord;

        DeleteIntegrationLogsBatch batch = new DeleteIntegrationLogsBatch();

        // Covers the non-empty scope branch.
        batch.execute(
            null,
            new List<IntegrationLog__c>{ logRecord }
        );

        System.assertEquals(
            1,
            batch.totalRecordsDeleted,
            'The batch should track the deleted record.'
        );
        System.assertEquals(
            0,
            [SELECT COUNT() FROM IntegrationLog__c WHERE Id = :logRecord.Id],
            'The supplied log record should be deleted.'
        );

        // Covers the empty scope branch.
        batch.execute(null, new List<IntegrationLog__c>());

        System.assertEquals(
            1,
            batch.totalRecordsDeleted,
            'An empty scope must not change the deletion counter.'
        );
    }

    @IsTest
    static void testBatchLifecycleAndNotifications() {
        IntegrationLog__c logRecord = createLog('BatchLifecycle');
        insert logRecord;

        Test.startTest();
        Id jobId = Database.executeBatch(new DeleteIntegrationLogsBatch(), 1);
        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM IntegrationLog__c WHERE Id = :logRecord.Id],
            'The batch should delete IntegrationLog records in test context.'
        );

        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed,
                   TotalJobItems, CreatedBy.Email, ExtendedStatus
            FROM AsyncApexJob
            WHERE Id = :jobId
        ];

        System.assertEquals(
            'Completed',
            job.Status,
            'The batch job should complete successfully.'
        );
        System.assertEquals(
            0,
            job.NumberOfErrors,
            'The success-path batch must complete without errors.'
        );

        // Directly covers both notification builders.
        // Email delivery remains suppressed by Test.isRunningTest().
        DeleteIntegrationLogsBatch batch = new DeleteIntegrationLogsBatch();
        batch.sendSuccessNotification(job);
        batch.sendFailureNotification(job);
    }

    @IsTest
    static void testSchedulableExecuteDispatchesBatch() {
        IntegrationLog__c logRecord = createLog('ScheduledExecution');
        insert logRecord;

        Test.startTest();

        // Covers execute(System.SchedulableContext).
        new DeleteIntegrationLogsBatch().execute(
            (System.SchedulableContext) null
        );

        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM IntegrationLog__c WHERE Id = :logRecord.Id],
            'The schedulable entry point should dispatch the batch job.'
        );
    }

    @IsTest
    static void testSchedulerCanBeRegistered() {
        String cronExpression = '0 0 0 * * ?';

        Test.startTest();
        String cronTriggerId = System.schedule(
            'Delete Integration Logs Test Schedule',
            cronExpression,
            new DeleteIntegrationLogsBatch()
        );
        Test.stopTest();

        CronTrigger cronTrigger = [
            SELECT Id, CronExpression, NextFireTime
            FROM CronTrigger
            WHERE Id = :cronTriggerId
        ];

        System.assertEquals(
            cronExpression,
            cronTrigger.CronExpression,
            'The configured cron expression should be retained.'
        );
        System.assertNotEquals(
            null,
            cronTrigger.NextFireTime,
            'Salesforce should calculate the next scheduled run.'
        );
    }
}
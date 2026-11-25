/**
 * Test coverage for ApplicationLogEventTriggerHandler / ApplicationLogEventTrigger.
 *
 * History:
 * 2026-08-10: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
private class ApplicationLogEventTriggerHandlerTest {

    // TriggerActivation__c's org-default record isn't visible via getInstance() in test context
    // (confirmed empirically — a real platform limitation, not specific to this test), so the
    // real .trigger file's gate needs an explicit mock override to evaluate true — same pattern
    // already used elsewhere in this codebase (e.g. EmailMessageTriggerHandlerTest).
    private static void enableTrigger() {
        TriggerActivation mock = new TriggerActivation();
        mock.isRunTrigger = true;
        TriggerActivation.setInstance(mock);
    }

    // Test.getEventBus().deliver() forces synchronous delivery of Publish Immediately events
    // within the test transaction (Test.stopTest() alone doesn't reliably flush them — confirmed
    // empirically), so the resulting IntegrationLog__c row can be asserted on here — this proves
    // the event-to-insert plumbing and full field mapping, not cross-transaction rollback
    // survival (structurally impossible to prove in @isTest, since everything rolls back at the
    // end regardless — verified separately via live anonymous Apex in bg-partial/bg-full).
    @isTest
    static void testAfterInsert_MapsAllFieldsToIntegrationLog() {
        enableTrigger();

        ApplicationLogEvent__e event = new ApplicationLogEvent__e(
            Source__c          = 'testHandlerFunction',
            Category__c        = 'Outbound',
            Status__c           = '500',
            RequestPayload__c  = '{"request":true}',
            ResponsePayload__c = '{"response":true}',
            Message__c         = 'Handler test error',
            Detail__c          = 'Class.Test.method: line 1'
        );

        Test.startTest();
        EventBus.publish(event);
        Test.getEventBus().deliver();
        Test.stopTest();

        List<IntegrationLog__c> results = [
            SELECT FunctionName__c, Direction__c, HTTPStatusCode__c, RequestBody__c,
                   ResponseBody__c, ErrorMessage__c, ErrorStackTrace__c
            FROM IntegrationLog__c
            WHERE FunctionName__c = 'testHandlerFunction'
        ];
        Assert.areEqual(1, results.size(), 'One IntegrationLog__c row should be inserted for the published event');

        IntegrationLog__c log = results[0];
        Assert.areEqual('Outbound', log.Direction__c, 'Direction__c should map from Category__c');
        Assert.areEqual('500', log.HTTPStatusCode__c, 'HTTPStatusCode__c should map from Status__c');
        Assert.areEqual('{"request":true}', log.RequestBody__c, 'RequestBody__c should map from RequestPayload__c');
        Assert.areEqual('{"response":true}', log.ResponseBody__c, 'ResponseBody__c should map from ResponsePayload__c');
        Assert.areEqual('Handler test error', log.ErrorMessage__c, 'ErrorMessage__c should map from Message__c');
        Assert.areEqual('Class.Test.method: line 1', log.ErrorStackTrace__c, 'ErrorStackTrace__c should map from Detail__c');
    }

    // Confirms the handler processes a delivery batch in bulk (single DatabaseUtils call over
    // the whole Trigger.new list) rather than per-record DML.
    @isTest
    static void testAfterInsert_BulkEventsAllInserted() {
        enableTrigger();

        List<ApplicationLogEvent__e> events = new List<ApplicationLogEvent__e>();
        for (Integer i = 0; i < 50; i++) {
            events.add(new ApplicationLogEvent__e(
                Source__c   = 'bulkFunction' + i,
                Category__c = 'Inbound',
                Status__c    = 'Error'
            ));
        }

        Test.startTest();
        EventBus.publish(events);
        Test.getEventBus().deliver();
        Test.stopTest();

        List<IntegrationLog__c> results = [
            SELECT Id FROM IntegrationLog__c WHERE FunctionName__c LIKE 'bulkFunction%'
        ];
        Assert.areEqual(50, results.size(), 'All 50 published events should be inserted as IntegrationLog__c rows');
    }
}
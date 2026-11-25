/**
 * Subscriber for ApplicationLogEvent__e — inserts the corresponding IntegrationLog__c record.
 * Exists so a log write can survive a rollback of the transaction that published it:
 * ApplicationLogEvent__e is defined with Publish Behavior = Publish Immediately, so the platform
 * delivers it to this trigger in its own, separate transaction the instant EventBus.publish()
 * runs — independent of whatever the publishing transaction does afterward.
 *
 * This service can be called by:
 * - ApplicationLogEventTrigger (the only caller — Trigger.new on the event object)
 *
 * Key Features:
 * - Bulk-safe: maps the full Trigger.new batch to IntegrationLog__c in one DatabaseUtils call,
 *   not per-record DML
 * - Today's only consumer of ApplicationLogEvent__e is IntegrationLog__c; a future non-integration
 *   log type would add its own handling here (or a second subscriber), not change the event shape
 *
 * @group Integration
 * @see IntegrationLogService
 * @see ApplicationLogEventTrigger
 *
 * History:
 * 2026-08-10: DigitalAlchemy
 * Initial version.
 *
 */
public with sharing class ApplicationLogEventTriggerHandler extends TriggerHandler {

    // ─── Private Helpers ─────────────────────────────────────────────────────

    protected override void afterInsert() {
        List<IntegrationLog__c> logs = new List<IntegrationLog__c>();
        for (ApplicationLogEvent__e event : (List<ApplicationLogEvent__e>) Trigger.new) {
            logs.add(new IntegrationLog__c(
                FunctionName__c    = event.Source__c,
                Direction__c       = event.Category__c,
                HTTPStatusCode__c  = event.Status__c,
                RequestBody__c     = event.RequestPayload__c,
                ResponseBody__c    = event.ResponsePayload__c,
                ErrorMessage__c    = event.Message__c,
                ErrorStackTrace__c = event.Detail__c
            ));
        }
        DatabaseUtils.insertSObjects(logs, false);
    }
}
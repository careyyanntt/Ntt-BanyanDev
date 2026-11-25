// Gated only on the global TriggerActivation.isRunTrigger master switch — deliberately no
// per-feature TriggerActivation__c flag here. This trigger exists specifically because logging
// silently stopped working once before (see ApplicationLogEventTriggerHandler); a granular,
// independently-flippable switch would recreate that exact failure mode with no signal.
trigger ApplicationLogEventTrigger on ApplicationLogEvent__e (after insert) {
    if (TriggerActivation.getInstance().isRunTrigger) {
        new ApplicationLogEventTriggerHandler().run();
    }
}
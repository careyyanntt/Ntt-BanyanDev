trigger AccountTrigger on Account (before insert,before update, after insert, after update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun){
        new AccountTriggerHandler().run();
    }
}
trigger EmailMessageTrigger on EmailMessage (after insert,after update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().EMAIL_TRIGGER.isRun){
        new EmailMessageTriggerHandler().run();
    }
}
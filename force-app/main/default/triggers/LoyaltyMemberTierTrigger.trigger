trigger LoyaltyMemberTierTrigger on LoyaltyMemberTier (before insert,before update,after insert,after update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().MEMBERTIER_TRIGGER.isRun){
        new LoyaltyMemberTierTriggerHandler().run();
    }
}
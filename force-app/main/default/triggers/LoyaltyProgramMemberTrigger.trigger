trigger LoyaltyProgramMemberTrigger on LoyaltyProgramMember (before update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().MEMBER_TRIGGER.isRun){
        new LoyaltyProgramMemberTriggerHandler().run();
    }
}
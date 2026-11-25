trigger CaseTrigger on Case (before insert, before update, after insert, after update) {
    Boolean isActivate = true;
    if(isActivate){
        new CaseTriggerHandler().run();
    }
}
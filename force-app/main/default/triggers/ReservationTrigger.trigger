trigger ReservationTrigger on Reservation__c  (before insert,before update, after insert, after update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun){
         new ReservationTriggerHandler().newRecords(Trigger.new)
                                        .oldRecords(Trigger.old)
                                        .oldMap(Trigger.oldMap)
                                        .run();
    }
}
public class ReservationUpdateStatusBackQueueable implements Queueable {
    public List<Reservation__c> toBeUpdates = new List<Reservation__c>();

    public ReservationUpdateStatusBackQueueable(List<Reservation__c> reservationToUpdates) {
        this.toBeUpdates = reservationToUpdates;
    }
    public void execute(QueueableContext context) {
        this.execute();
    }

    public void execute(){
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = false; 
        if(!Test.isRunningTest()) update this.toBeUpdates;
    }
}
@isTest 
public class ReservationUpdateStatusBackQueueableTest {
    
    @isTest 
    static void testAll(){
        ReservationUpdateStatusBackQueueable queue = new ReservationUpdateStatusBackQueueable(new List<Reservation__c>());
        queue.execute();
    }
}
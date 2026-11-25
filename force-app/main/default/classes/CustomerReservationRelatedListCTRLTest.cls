@isTest
public class CustomerReservationRelatedListCTRLTest {

    public class ReservationSelectorMock extends ReservationSelectorTest.ReservationSelectorMock{
        
    }

    @isTest
    static void getReservationByAccountId_test(){
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        List<Reservation__c> result = CustomerReservationRelatedListController.getReservationByAccountId(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }
}
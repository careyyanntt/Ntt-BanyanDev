@isTest
public class CustomerCaseRelatedListControllerTest {

    public class CaseSelectorMock extends CaseSelectorTest.CaseSelectorMock{
    }

    @isTest
    static void getCaseByAccountId_test(){
        CaseSelector.setInstance(new CaseSelectorMock());

        Test.startTest();
        List<Case> result = CustomerCaseRelatedListController.getCaseByAccountId(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void getCaseByReservationId_test(){
        CaseSelector.setInstance(new CaseSelectorMock());

        Test.startTest();
        List<Case> result = CustomerCaseRelatedListController.getCaseByReservationId(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }
}
@isTest
public class EmployeeWidgetControllerTest {

    public class ReservationSelectorMock extends ReservationSelectorTest.ReservationSelectorMock{
        public override List<Reservation__c> selectReservationByAccountId(Id accountId){
            return new List<Reservation__c>();
        }
        public override List<Reservation__c> selectReservationToday(){
            return new List<Reservation__c>{
                new Reservation__c(NoOfNights__c = 3, TotalUSD__c = 500)
            };
        }
        public override List<Reservation__c> selectMemberReservationToday(){
            return new List<Reservation__c>{
                new Reservation__c(NoOfNights__c = 2, TotalUSD__c = 300)
            };
        }
        public override List<Reservation__c> selectQualifyReservationByAccountId(Id accountId){
            return new List<Reservation__c>{
                new Reservation__c(NoOfNights__c = 5, TotalUSD__c = 1000)
            };
        }
    }

    public class UserSessionSelectorMock implements UserSessionSelector.IUserSessionSelector{
        public User selectUserInfo(Id userId){
            User mockUser = new User(
                Id = UserInfo.getUserId(),
                UserName = 'testuser@test.com',
                Hotel_Id__c = 'TEST_HOTEL'
            );
            return mockUser;
        }
        public List<UserLoginSession__c> selectUserLoginSessionBySessionId(String sessionId){
            return new List<UserLoginSession__c>();
        }
        public UserLoginSession__c selectUserLoginSessionBySessionId(String sessionId, String action){
            return new UserLoginSession__c();
        }
    }

    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock{

    }

    @isTest
    static void getAllGuestArrivalToday_test(){
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getAllGuestArrivalToday();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(1, result.value, 'Value should be 1');
        System.assertEquals('All Guest arrivals today', result.reportName, 'Report name should match');
    }

    @isTest
    static void getAllMemberArrivalToday_test(){
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getAllMemberArrivalToday();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(1, result.value, 'Value should be 1');
        System.assertEquals('Member arrivals today', result.reportName, 'Report name should match');
    }

    @isTest
    static void getPropertySignupMTD_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getPropertySignupMTD();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals('Property Signups MTD', result.reportName, 'Report name should match');
    }

    @isTest
    static void getPropertySignupYTD_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getPropertySignupYTD();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals('Property Signups YTD', result.reportName, 'Report name should match');
    }

    @isTest
    static void getQualifyStay_test(){
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getQualifyStay(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        // System.assertEquals(5, result.value, 'Value should be 5 nights');
        // System.assertEquals('Total Qualified Nights', result.reportName, 'Report name should match');
    }

    @isTest
    static void getTotalSpend_test(){
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getTotalSpend(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        // System.assertEquals(1000, result.value, 'Value should be 1000');
        // System.assertEquals('Total Qualified Member Spend (USD)', result.reportName, 'Report name should match');
    }

    @isTest
    static void getAvailableVoucher_test(){
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        EmployeeWidgetController.WidgetReport result = EmployeeWidgetController.getAvailableVoucher(null);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        // System.assertEquals(1, result.value, 'Value should be 1');
        // System.assertEquals('Total Available Vouchers', result.reportName, 'Report name should match');
    }
}
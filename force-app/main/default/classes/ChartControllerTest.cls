@isTest
public class ChartControllerTest {

    public class UserSelectorMock implements UserSelector.IUserSelector{
        public User selectUserInfoById(Id userId){
            User mockUser = new User(
                Id = UserInfo.getUserId(),
                Hotel_Id__c = 'TEST_HOTEL'
            );
            return mockUser;
        }
        public List<User> selectUserInfoByIds(Set<Id> userIds){
            return new List<User>();
        }
        public List<User> selectUserByProfiles(Set<String> profileIds){
            return new List<User>();
        }
        public List<User> selectUserByEmail(Set<String> emailIds){
            return new List<User>();
        }
        public List<User> selectMemberPortalGuestByEmail(Set<String> memberEmailIds){
            return new List<User>();
        }
        public List<User> selectMemberPortalGuestByMobilePhone(Set<String> phoneIds){
            return new List<User>();
        }
        public List<User> selectActiveUserByProfileAndName(String profileName, String userName){
            return new List<User>();
        }
        public List<User> selectOwnerEligibilityByIds(Set<Id> userIds){
            return new List<User>();
        }
    }

    public class ChartSelectorMock implements ChartSelector.IChartSelector{
        public List<AggregateResult> selectEnrollmentByPropertyId(String hotelId, Integer scopeYear){
            return new List<AggregateResult>();
        }
        public List<AggregateResult> selectTierChangeByProperty(String hotelId, Integer scopeYear){
            return new List<AggregateResult>();
        }
    }

    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock{
        
    }

    @isTest
    static void getEnrollmentByProperty_test(){
        UserSelector.setInstance(new UserSelectorMock());
        ChartSelector.setInstance(new ChartSelectorMock());

        Test.startTest();
        ChartController.MonthlyCount result = ChartController.getEnrollmentByProperty();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals('TEST_HOTEL', result.propertyName, 'Property name should match');
        System.assertEquals(12, result.thisYearCount.size(), 'This year should have 12 months');
        System.assertEquals(12, result.lastYearCount.size(), 'Last year should have 12 months');
    }

    @isTest
    static void getTierChangeByProperty_test(){
        UserSelector.setInstance(new UserSelectorMock());
        ChartSelector.setInstance(new ChartSelectorMock());

        Test.startTest();
        ChartController.MonthlyCount result = ChartController.getTierChangeByProperty();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(12, result.thisYearCount.size(), 'This year should have 12 months');
        System.assertEquals(12, result.lastYearCount.size(), 'Last year should have 12 months');
    }

    @isTest
    static void getEnrollmentByPropertyMTD_test(){
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        List<AggregateResult> result = ChartController.getEnrollmentByPropertyMTD(10);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }
}
@isTest
public class UserSessionControllerTest {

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
            UserLoginSession__c session = new UserLoginSession__c(
                SessionID__c = sessionId,
                UserName__c = 'testuser@test.com',
                LoginName__c = 'Test User',
                Action__c = action
            );
            return session;
        }
    }

    public class PropertySelectorMock extends PropertySelectorTest.PropertySelectorMock{
        public override Property__c selectPropertyByHotelId(String hotelId){
            return new Property__c(Name = 'Test Hotel');
        }
    }

    @isTest
    static void getUserInfo_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());

        Test.startTest();
        UserSessionController.UserSession result = UserSessionController.getUserInfo();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(true, result.isSessionAuthenticate, 'Session should be authenticated');
    }

    @isTest
    static void getUserLoginSession_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        PropertySelector.setInstance(new PropertySelectorMock());

        Test.startTest();
        UserSessionController.UserSession result = UserSessionController.getUserLoginSession();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(true, result.isSessionAuthenticate, 'Session should be authenticated');
    }

    @isTest
    static void setUserLoginSession_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        PropertySelector.setInstance(new PropertySelectorMock());

        Test.startTest();
        UserSessionController.UserSession result = UserSessionController.setUserLoginSession('John Doe');
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(true, result.isSessionAuthenticate, 'Session should be authenticated');
        System.assertEquals('John Doe', result.LoginName, 'Login name should match');
    }

    @isTest
    static void validateAndLogUserSession_test(){
        UserSessionSelector.setInstance(new UserSessionSelectorMock());

        Test.startTest();
        UserSessionController.UserSession result = UserSessionController.validateAndLogUserSession('TEST_ACTION');
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }
}
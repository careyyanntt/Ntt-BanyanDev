@isTest
public class UserSessionSelectorTest {
    public class UserSessionSelectorMock implements UserSessionSelector.IUserSessionSelector{
        public User selectUserInfo(Id userId){
            return new User();
        }
        public List<UserLoginSession__c> selectUserLoginSessionBySessionId(String sessionId){
            return new List<UserLoginSession__c>();
        }
        public UserLoginSession__c selectUserLoginSessionBySessionId(String sessionId, String action){
            return new UserLoginSession__c();
        }
    }
    @isTest
    static void selectUserInfo(){
        UserSessionSelector.selectUserInfo(null);

        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        UserSessionSelector.selectUserInfo(null);
    }
    @isTest
    static void selectUserLoginSessionBySessionId(){
        UserSessionSelector.selectUserLoginSessionBySessionId('testSessionId');

        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        UserSessionSelector.selectUserLoginSessionBySessionId('testSessionId');
    }
    @isTest
    static void selectUserLoginSessionBySessionIdWithAction(){
        UserSessionSelector.selectUserLoginSessionBySessionId('testSessionId', 'testAction');

        UserSessionSelector.setInstance(new UserSessionSelectorMock());
        UserSessionSelector.selectUserLoginSessionBySessionId('testSessionId', 'testAction');
    }
}
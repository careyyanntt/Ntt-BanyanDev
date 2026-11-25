public with sharing class UserSessionSelector {
    public interface IUserSessionSelector {
        User selectUserInfo(Id userId);
        List<UserLoginSession__c> selectUserLoginSessionBySessionId(String sessionId);
        UserLoginSession__c selectUserLoginSessionBySessionId(String sessionId,String action);
    }
    @TestVisible 
    private static IUserSessionSelector instance; 
    public static IUserSessionSelector getInstance(){
        if(UserSessionSelector.instance == null)  setInstance(new UserSessionSelectorImpl());
        return UserSessionSelector.instance;
    }
    public static void setInstance(IUserSessionSelector thisInstance){
        UserSessionSelector.instance = thisInstance;
    }
    public UserSessionSelector() {}
    public static User selectUserInfo(Id userId){
        return getInstance().selectUserInfo(userId);
    }
    public static List<UserLoginSession__c> selectUserLoginSessionBySessionId(String sessionId){
        return getInstance().selectUserLoginSessionBySessionId(sessionId);
    }
    public static UserLoginSession__c selectUserLoginSessionBySessionId(String sessionId,String action){
        return getInstance().selectUserLoginSessionBySessionId(sessionId,action);
    }

    public class UserSessionSelectorImpl implements IUserSessionSelector{
        public User selectUserInfo(Id userId){
            List<User> users = [SELECT  Id, 
                            UserName,
                            Hotel_Id__c 
                    FROM User 
                    WHERE Id =: userId ];
            if(!users.isEmpty()) return users.get(0);
            return null;
        }
        public List<UserLoginSession__c> selectUserLoginSessionBySessionId(String sessionId){
            return [
                SELECT  Id, 
                        Name, 
                        SessionID__c, 
                        Username__c, 
                        LoginName__c,
                        Action__c
                FROM UserLoginSession__c
                WHERE SessionID__c = :sessionId
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        }
        public UserLoginSession__c selectUserLoginSessionBySessionId(String sessionId,String action){
            List<UserLoginSession__c> sessions = [
                SELECT  Id, 
                        Name, 
                        SessionID__c, 
                        Username__c, 
                        LoginName__c,
                        Action__c
                FROM UserLoginSession__c
                WHERE SessionID__c = :sessionId and 
                        Action__c = :action
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
            if(!sessions.isEmpty()) return sessions.get(0);
            return new UserLoginSession__c();
        }
    }
}
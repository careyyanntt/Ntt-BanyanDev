public without sharing class UserSessionController {
    public static final String LOGIN_ACTION = 'LOGIN';
    @AuraEnabled
    public static UserSession getUserInfo() {
        User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
        UserSession session = new UserSession();
        session.sessionID = getCurrentSession();
        session.userName = thisUser.UserName;
        session.LoginName = 'autocreate';
        session.isSessionAuthenticate = true;
        UserLoginSession__c logSession = createUserLoginSession(session,LOGIN_ACTION);
        insert logSession;
        return session;
    }
    @AuraEnabled
    public static UserSession getUserLoginSession(){
        User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
        UserSession session = new UserSession();
        Property__c hotel = PropertySelector.selectPropertyByHotelId(thisUser.Hotel_Id__c);
        session.sessionID = getCurrentSession();
        session.hotelId = thisUser.Hotel_Id__c;
        session.hotel   = hotel;
        UserLoginSession__c loginSession = UserSessionSelector.selectUserLoginSessionBySessionId(session.sessionID, LOGIN_ACTION);
        session.userName = loginSession.UserName__c; 
        session.LoginName = loginSession.LoginName__c; 
        session.isSessionAuthenticate = true;
        return session;
    }
    @AuraEnabled
    public static UserSession setUserLoginSession(String userLogName) {
        User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
        Property__c hotel = PropertySelector.selectPropertyByHotelId(thisUser.Hotel_Id__c);
        UserSession session = new UserSession();
        session.sessionID = getCurrentSession();
        session.userName = thisUser.UserName;
        session.LoginName = userLogName;
        session.isSessionAuthenticate = true;
        session.hotelId = thisUser.Hotel_Id__c;
        session.hotel   = hotel;
        UserLoginSession__c logSession = createUserLoginSession(session,LOGIN_ACTION);
        insert logSession;
        return session;
    }
    @AuraEnabled 
    public static UserSession validateAndLogUserSession(String actionSession){
        UserSession session = new UserSession();
        session.sessionID = getCurrentSession();
        UserLoginSession__c loginSession = UserSessionSelector.selectUserLoginSessionBySessionId(session.sessionID, LOGIN_ACTION);
        if(loginSession.Id == null){
            session.isSessionAuthenticate = false; 
            return session;
        }
        session.userName = loginSession.UserName__c; 
        session.LoginName = loginSession.LoginName__c; 
        session.isSessionAuthenticate = true;
        UserLoginSession__c thisSession = createUserLoginSession(loginSession, actionSession);
        insert thisSession;
        return session;
    }


    public class UserSession{
        @AuraEnabled public String  sessionID                   {get;set;}
        @AuraEnabled public String  userName                    {get;set;}
        @AuraEnabled public String  loginName                   {get;set;}
        @AuraEnabled public String  action                      {get;set;}
        @AuraEnabled public Boolean isSessionAuthenticate       {get;set;}
        @AuraEnabled public String  hotelId                     {get;set;}
        @AuraEnabled public Property__c  hotel                  {get;set;}
    }
    private static String getCurrentSession(){
        return UserInfo.getOrganizationId() + UserInfo.getSessionId().substring(15);
    }
    private static UserLoginSession__c createUserLoginSession(Usersession session, String sessionAction){
        UserLoginSession__c logSession = new UserLoginSession__c( 
            SessionID__c = session.sessionID, 
            UserName__c = session.userName, 
            LoginName__c = session.LoginName,
            Action__c = sessionAction
        );

        return logSession;
    }
    private static UserLoginSession__c createUserLoginSession(UserLoginSession__c existSession, String sessionAction){
        UserLoginSession__c logSession = new UserLoginSession__c( 
            SessionID__c = existSession.SessionID__c, 
            UserName__c = existSession.UserName__c, 
            LoginName__c = existSession.LoginName__c,
            Action__c = sessionAction
        );

        return logSession;
    }
}
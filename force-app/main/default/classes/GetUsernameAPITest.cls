@isTest
public class GetUsernameAPITest {
    @testSetup
    static void setUp() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'HOTEL001',
            PMSInstance__c = 'INSTANCE1',
            PMSHotelId__c = 'HOTEL001'
        );
        insert property;

        createPhoneMember();

        createEmailMember();
    }

    @isTest
    private static void queryMemberByPhone() {
        String phone = '+8610000000000';
        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.addParameter('verificationmethod', 'phone');
        req.addParameter('value', phone);
        RestContext.request = req;
        RestContext.response= res;

        GetUsernameAPI.query();

        Map<String, Object> resObj = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> dataObj = (Map<String, Object>)resObj.get('data');
        Assert.isNotNull(dataObj.get('MembershipNumber'));
    }

    @isTest
    private static void queryMemberByEmail() {
        String email = 'firstname.lastname@gmail.com';
        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.addParameter('verificationmethod', 'email');
        req.addParameter('value', email);
        RestContext.request = req;
        RestContext.response= res;

        GetUsernameAPI.query();

        Map<String, Object> resObj = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> dataObj = (Map<String, Object>)resObj.get('data');
        Assert.isNotNull(dataObj.get('MembershipNumber'));
    }

    @isTest
    private static void testException() {
        String email = null;
        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.addParameter('verificationmethod', 'email');
        req.addParameter('value', email);
        RestContext.request = req;
        RestContext.response= res;

        GetUsernameAPI.query();
    }

    private static void createPhoneMember() {
        String firstName = 'firstname';
        String lastName = 'lastname';
        String alternativeFirstName = 'alterfirstname';
        String alternativeLastName = 'alterlastname';
        String alternateName = alternativeLastName + alternativeFirstName;
        String personMobilePhone = '+8610000000000';
        String unionId = 'some union id';
        String source = 'WeChat Mini Program';

        Map<String, String> reqBody = new Map<String, String>();
        reqBody.put('FirstName', firstName);
        reqBody.put('LastName', lastName);
        reqBody.put('MobilePhone', personMobilePhone);
        reqBody.put('AlternativeFirstName', alternativeFirstName);
        reqBody.put('AlternativeLastName', alternativeLastName);
        reqBody.put('AlternateName', alternateName);
        reqBody.put('UnionId', unionId);
        reqBody.put('Source', source);
        reqBody.put('Hotel', 'HOTEL001');


        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.requestBody     = Blob.valueOf(JSON.serialize(reqBody));
        RestContext.request = req;
        RestContext.response= res;

        EnrollMemberByPhoneAPI.enrollMember();
    }

    private static void createEmailMember() {
        String identifier = null;
        String firstName = 'firstname';
        String lastName = 'lastname';
        String fullName = firstName + ' ' + lastName;
        String email = firstName + '.' + lastName + '@gmail.com';
        String link = null;
        String username = email + '.withbanyan.bg.com';
        String locale = null;
        String provider = null;
        String siteLoginUrl = 'https://groupbanyan.my.site.com/MemberPortal';
        Map<String, String> attributeMap = new Map<String, String>{
                    'username' => username,
                    'email' => email,
                    'RegisterProperty__c' => '',
                    'MarketingOptIn__c' => 'true',
                    'AcceptTermAndCondition__c' => 'true',
                    'phone' => '',
                    'lastName' => lastName,
                    'firstName' => firstName
        };
        String idToken = null;
        String userInfoJSONString = null;

        Auth.UserData userData = new Auth.UserData(identifier, firstName, lastName, fullName, email, link, username, locale, provider, siteLoginUrl, attributeMap, idToken, userInfoJSONString);

        Id profileId = [select id from profile where name = 'MemberPortalGuest'].Id;
        String customUserDataMap = null; 
        String experienceId = null;
        String password = 'Test123!';
                
        MemberPortalRegistrationHandler memberReg = new MemberPortalRegistrationHandler();
        User usr = memberReg.createUser(profileId, userData, customUserDataMap, experienceId, password);
        insert usr;
        System.setPassword(usr.Id, password);
    }
}
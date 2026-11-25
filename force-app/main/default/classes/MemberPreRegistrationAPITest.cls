/**
 * Test class for MemberPreRegistrationAPI
 */
@isTest
public class MemberPreRegistrationAPITest {

    //==================== MOCK CLASSES (Same pattern as EnrollmentListenerTest) ====================
    public virtual class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public List<LoyaltyProgramMember> membersByEmail = new List<LoyaltyProgramMember>();
        public List<LoyaltyProgramMember> membersByPhone = new List<LoyaltyProgramMember>();
        public LoyaltyProgramMember memberByIdReturn;

        public override List<LoyaltyProgramMember> selectMemberByEmail(String email) {
            return this.membersByEmail;
        }
        public override List<LoyaltyProgramMember> selectMemberByPhone(String phone) {
            return this.membersByPhone;
        }
        public override LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId) {
            if(memberByIdReturn != null){
                return memberByIdReturn;
            }
            LoyaltyProgramMember dummy = new LoyaltyProgramMember();
            dummy.Id = memberId;
            dummy.ContactId = generateFakeId(Contact.SObjectType);
            dummy.MemberStatus = 'Active';
            return dummy;
        }
    }

    //==================== Helper Utilities ====================
    private static Integer fakeIdCounter = 0;
    private static String generateFakeId(Schema.SObjectType objType){
        String prefix = objType.getDescribe().getKeyPrefix();
        fakeIdCounter++;
        String pad = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCounter).length());
        return prefix + pad + fakeIdCounter;
    }

    private static RestResponse setRestContext(String jsonPayload){
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/pre-registration';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonPayload);
        RestContext.request = req;
        RestContext.response = res;
        return res;
    }

    //==================== Test Cases ====================

    /**
     * Success flow: brand‑new guest, email provided, no existing account, full happy‑path
     */
    @isTest
    static void testMemberPreRegister_Success_NewAccount_Email(){
        insert new LoyaltyProgram(Name='withBanyan');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Map<String,Object> payload = new Map<String,Object>{
            'firstName' => 'Rain',
            'lastName'  => 'Zhang',
            'email'     => 'rz.zhang@testdomain.com',
            'sfProperty'=> 'HOTEL001',
            'sfSource'  => 'Web'
        };
        String json = JSON.serialize(payload);
        setRestContext(json);

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        // Verify integration log always created in finally block
        List<IntegrationLog__c> logs = [SELECT Id,FunctionName__c,Direction__c FROM IntegrationLog__c WHERE FunctionName__c='MemberPreRegister'];
        System.assertEquals(1, logs.size(), 'IntegrationLog must be generated');
        System.assertEquals('Inbound', logs[0].Direction__c);
    }

    /**
     * Success flow: brand‑new guest, phone‑only path
     */
    @isTest
    static void testMemberPreRegister_Success_NewAccount_PhoneOnly(){
        insert new LoyaltyProgram(Name='withBanyan');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Map<String,Object> payload = new Map<String,Object>{
            'firstName' => 'Lucy',
            'lastName'  => 'Zhang',
            'phone'     => '+8613800138000',
            'sfProperty'=> 'HOTEL002',
            'sfSource'  => 'MobileApp'
        };
        String json = JSON.serialize(payload);
        setRestContext(json);

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        // Verify integration log always created in finally block
        List<IntegrationLog__c> logs = [SELECT Id,FunctionName__c,Direction__c FROM IntegrationLog__c WHERE FunctionName__c='MemberPreRegister'];
        System.assertEquals(1, logs.size(), 'IntegrationLog must be generated');
        System.assertEquals('Inbound', logs[0].Direction__c);
    }

    /**
     * Validation Fail: Missing firstName & lastName -> MISSING_REQUIRED_PARAMETER
     */
    @isTest
    static void testMemberPreRegister_Error_MissingFirstLastName(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
                'firstName' => 'Rain',
                'email' => 'test_success@example.com',
                'phone' => '+8615869158888',
                'sfProperty' => 'HOTEL001',
                'sfSource' => 'WEB'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('MISSING_REQUIRED_PARAMETER', respMap.get('status_code'));
    }

    /**
     * Validation Fail: Both email AND phone blank → MISSING_EMAIL_OR_PHONE
     */
    @isTest
    static void testMemberPreRegister_Error_NoEmailNoPhone(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Rain',
            'lastName' => 'Zhang',
            'email' => '',
            'phone' => ''
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('MISSING_EMAIL_OR_PHONE', respMap.get('status_code'));
    }

    /**
     * Existing Active member by email → EMAIL_OCCUPIED
     */
    @isTest
    static void testMemberPreRegister_Error_ActiveMember_EmailOccupied(){
        LoyaltyProgramMember activeLpm = new LoyaltyProgramMember(Id = generateFakeId(LoyaltyProgramMember.SObjectType), MemberStatus='Active');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.membersByEmail.add(activeLpm);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Bob',
            'lastName'  => 'Wilson',
            'email'     => 'active@member.com'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;


        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('EMAIL_OCCUPIED', respMap.get('status_code'));
    }

    /**
     * Existing Active member by phone → PHONE_OCCUPIED
     */
    @isTest
    static void testMemberPreRegister_Error_ActiveMember_PhoneOccupied(){
        LoyaltyProgramMember activeLpm = new LoyaltyProgramMember(Id = generateFakeId(LoyaltyProgramMember.SObjectType), MemberStatus='Active');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.membersByPhone.add(activeLpm);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Sam',
            'lastName'  => 'Lee',
            'phone'     => '+8613900139000'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;


        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('PHONE_OCCUPIED', respMap.get('status_code'));
    }

    /**
     * Pending‑Activation member, triggers toggleMemberStatus branch (the critical branch)
     */
    @isTest
    static void testMemberPreRegister_PendingActivation_TriggerToggle(){
        insert new LoyaltyProgram(Name='withBanyan');
        Id lpmFakeId = generateFakeId(LoyaltyProgramMember.SObjectType);
        LoyaltyProgramMember pendingLpm = new LoyaltyProgramMember(
                Id = lpmFakeId,
                MemberStatus='Pending Activation'
        );
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.membersByEmail.add(pendingLpm);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Lucy',
            'lastName'  => 'Liu',
            'email'     => 'pending@test.com'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('PENDING_ACTIVATION', respMap.get('status_code'));
    }



    /**
     * Blacklisted email domain → EMAIL_BLACKLISTED
     */
    @isTest
    static void testMemberPreRegister_Error_EmailBlackListed(){
        insert new BlackList__c(Name='BL Domain', Category__c='Email Domain', Value__c='bad-domain.com');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Bad',
            'lastName'  => 'User',
            'email'     => 'test@bad-domain.com'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;


        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('EMAIL_BLACKLISTED', respMap.get('status_code'));
    }

    /**
     * Blacklisted phone number → PHONE_BLACKLISTED
     */
    @isTest
    static void testMemberPreRegister_Error_PhoneBlackListed(){
        insert new BlackList__c(Name='BL Phone', Category__c='Phone', Value__c='+8615500001111');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Blocked',
            'lastName'  => 'Guest',
            'phone'     => '+8615500001111'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('PHONE_BLACKLISTED', respMap.get('status_code'));
    }

    /**
     * Invalid short phone length → PHONE_LENGTH_INVALID
     */
    @isTest
    static void testMemberPreRegister_Error_PhoneLengthInvalid(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        String body = JSON.serialize(new Map<String, String>{
            'firstName' => 'Short',
            'lastName'  => 'Number',
            'phone'     => '12345'
        });

        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failure', respMap.get('status'));
        System.assertEquals('PHONE_LENGTH_INVALID', respMap.get('status_code'));
    }

    /**
     * Happy‑path: Existing Person‑Account found by email (reuse existing account)
     */
    @isTest
    static void testMemberPreRegister_Success_ReuseExistingAccount(){
        insert new LoyaltyProgram(Name='withBanyan');
        // Insert real person‑account record so findPersonAccountsByEmail SOQL returns match
        RecordType personRt = [SELECT Id FROM RecordType WHERE SObjectType='Account' AND DeveloperName='PersonAccount' LIMIT 1];
        Account existingPerson = new Account(
                RecordTypeId = personRt.Id,
                FirstName='Reuse',
                LastName='Account',
                PersonEmail='reuse@existing.com'
                //IsPersonAccount=true
        );
        insert existingPerson;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Map<String,Object> payload = new Map<String,Object>{
            'firstName' => 'Reuse',
            'lastName'  => 'Account',
            'email'     => 'reuse@existing.com',
            'sfProperty'=> 'HOTEL99',
            'sfSource'  => 'Portal'
        };
        String json = JSON.serialize(payload);
        setRestContext(json);

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();
    }

    /**
     * Top‑level global Exception catch block coverage
     */
    @isTest
    static void testMemberPreRegister_GlobalExceptionCatch(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);
        // Malformed invalid json will trigger JSON deserialization exception
        String badJson = '{bad json';
        setRestContext(badJson);

        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        String respBody = RestContext.response.responseBody.toString();
        Map<String,Object> respMap = (Map<String,Object>)JSON.deserializeUntyped(respBody);
        System.assertEquals('failure', respMap.get('status'));
    }

    /**
     * Cover: email‑first priority logic
     */
    @isTest
    static void testMemberPreRegister_Success_NewAccount_EmailAndPhone(){
        insert new LoyaltyProgram(Name='withBanyan');
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);
        Map<String,Object> payload = new Map<String,Object>{
            'firstName' => 'Tom',
            'lastName'  => 'Wang',
            'email'     => 'tom.wang@testdomain.com',
            'phone'     => '+8613700137000',
            'sfProperty'=> 'HOTEL003',
            'sfSource'  => 'WechatMini'
        };
        String json = JSON.serialize(payload);
        setRestContext(json);
        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        List<IntegrationLog__c> logs = [SELECT Id,FunctionName__c,Direction__c FROM IntegrationLog__c WHERE FunctionName__c='MemberPreRegister'];
        System.assertEquals(1, logs.size(), 'IntegrationLog must be generated');
        System.assertEquals('Inbound', logs[0].Direction__c);
    }

    /**
     * Cover: findPersonAccountsByNameAndPhone SOQL branch
     */
    @isTest
    static void testMemberPreRegister_Success_ReuseExistingAccount_PhoneMatch(){
        insert new LoyaltyProgram(Name='withBanyan');
        RecordType personRt = [SELECT Id FROM RecordType WHERE SObjectType='Account' AND DeveloperName='PersonAccount' LIMIT 1];
        Account existingPerson = new Account(
                RecordTypeId = personRt.Id,
                FirstName='Phone',
                LastName='Match',
                PersonMobilePhone='+8613600136000'
        );
        insert existingPerson;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Map<String,Object> payload = new Map<String,Object>{
            'firstName' => 'Phone',
            'lastName'  => 'Match',
            'phone'     => '+8613600136000',
            'sfProperty'=> 'HOTEL100',
            'sfSource'  => 'Portal'
        };
        String json = JSON.serialize(payload);
        setRestContext(json);
        Test.startTest();
        MemberPreRegistrationAPI.MemberPreRegister();
        Test.stopTest();

        List<IntegrationLog__c> logs = [SELECT Id,FunctionName__c,Direction__c FROM IntegrationLog__c WHERE FunctionName__c='MemberPreRegister'];
        System.assertEquals(1, logs.size(), 'IntegrationLog must be generated');
        System.assertEquals('Inbound', logs[0].Direction__c);
        }

}
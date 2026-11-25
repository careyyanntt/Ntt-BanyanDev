/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-29:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class GetAccountAssetsAPITest {
    @TestSetup
    static void makeData(){
        Account acc = new Account(Name = 'Test Member Account');
        insert acc;

        Account acc_2 = new Account(Name = 'Test Not Member Account');
        insert acc_2;

        Contact con = new Contact(
            AccountId =acc.Id,
            LastName = 'Member Account'
        );
        insert con;
        

        LoyaltyProgram lylPro = new LoyaltyProgram(
            Name = 'TestProgram',
            Status = 'Active'
        );
        insert lylPro;

        LoyaltyProgramMember ltyMem = new LoyaltyProgramMember(
            ContactId = con.Id,
            MemberType = 'Individual',
            MembershipNumber = 'MEM20260624001',
            MemberStatus = 'Active',
            EnrollmentDate = Date.today(),
            ProgramId = lylPro.Id
        );
        insert ltyMem;        
    }


    @isTest 
    static void testGetAccountAssets_MissParameter() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/assets';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetAccountAssetsAPI.getAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_ACCOUNT_ID', error.get('code'), 'error code should be MISSING_ACCOUNT_ID');
        }

    @isTest 
    static void testGetAccountAssets_SuccessScenario() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Account'];
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/assets';
        req.httpMethod = 'GET';
        req.params.put('accountId',acc.Id);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetAccountAssetsAPI.getAccountAssets();
        Test.stopTest();

        System.assertEquals(200, res.statusCode);

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals('success', result.get('status'));
        System.assertEquals('https://test.com/bg.png', data.get('backgroundUrl'));
        System.assertEquals('https://test.com/avatar.png', data.get('avatarUrl'));
    
    }

    @isTest 
    static void testGetAccountAssets_NoMember() {
        Account acc2 = [SELECT Id FROM Account WHERE Name = 'Test Not Member Account'];
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/assets';
        req.httpMethod = 'GET';
        req.params.put('accountId',acc2.Id);
        RestContext.request = req;
        RestContext.response = res;

        GetAccountAssetsAPI.isTestOverride  =false;
        Test.startTest();
        GetAccountAssetsAPI.getAccountAssets();
        Test.stopTest();

        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)response.get('data');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals(400, res.statusCode);
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        System.assertEquals('NO_MEMBER_FOUND', error.get('code'), 'error code should be NO_MEMBER_FOUND');
            
    }

    @isTest 
    static void testGetAccountAssets_NoUser() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Account'];
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/assets';
        req.httpMethod = 'GET';
        req.params.put('accountId',acc.Id);
        RestContext.request = req;
        RestContext.response = res;
        
        GetAccountAssetsAPI.isTestOverride = false;
        Test.startTest();
        GetAccountAssetsAPI.getAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode);
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('NO_USER_FOUND', error.get('code'), 'NO_USER_FOUND');
    }

    @isTest 
    static void testGetAccountAssets_SeverError() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/assets';
        req.httpMethod = 'POST';
        req.params.put('accountId','aaaa');
        RestContext.request = req;
        RestContext.response = res;

        GetAccountAssetsAPI.isTestOverride  =false;
        Test.startTest();
        GetAccountAssetsAPI.getAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode);
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'), 'SERVER_ERROR');
} 

    
}
/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-30:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class PatchAccountAssetsAPITest {
    @isTest 
    static void testPatchAccountAssetsAPI_MissAccountId() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'type' => 'avatar','url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_ACCOUNT_ID', error.get('code'), 'error code should be MISSING_ACCOUNT_ID');
    }

    @isTest 
    static void testPatchAccountAssetsAPI_MissType() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => '001BS00001bsrIaYAI','url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_TYPE', error.get('code'), 'error code should be MISSING_TYPE');
    }
    
    @isTest 
    static void testPatchAccountAssetsAPI_MissURL() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => '001BS00001bsrIaYAI','type' => 'avatar'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_URL', error.get('code'), 'error code should be MISSING_URL');
    }

    @isTest 
    static void testPatchAccountAssetsAPI_InvalidType() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => '001BS00001bsrIaYAI',
                                                             'type' => 'avatarl',
                                                             'url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('INVALID_TYPE', error.get('code'), 'error code should be INVALID_TYPE');
    }

    @isTest 
    static void testPatchAccountAssetsAPI_NoMember() {
        Account acc = new Account(Name = 'Test NotMember Account');
        insert acc;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id,
                                                             'type' => 'avatar',
                                                             'url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('NO_MEMBER_FOUND', error.get('code'), 'error code should be NO_MEMBER_FOUND');
    }

    @isTest 
    static void testPatchAccountAssetsAPI_NoUser() {
        Account acc = new Account(Name = 'Test NoUser Account');
        insert acc;

        Contact con = new Contact(
            AccountId =acc.Id,
            LastName = 'NoUser Account'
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
        
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id,
                                                             'type' => 'avatar',
                                                             'url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;
        
        PatchAccountAssetsAPI.isTestOverride = false;
        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('NO_USER_FOUND', error.get('code'), 'error code should be NO_USER_FOUND');

    }

    @isTest 
    static void testPatchAccountAssetsAPI_SuccessScenario() {
        Account acc = new Account(Name = 'Test User Account');
        insert acc;

        Contact con = new Contact(
            AccountId =acc.Id,
            LastName = 'NoUser Account'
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
        
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id,
                                                             'type' => 'avatar',
                                                             'url' => 'https://test.com/new-avatar.png'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;
        
        PatchAccountAssetsAPI.isTestOverride = true;
        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(true, response.get('success'));
    }

    @isTest 
    static void testPatchAccountAssetsAPI_SeverError() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => 'aaaaaaa',
                                                             'type' => 'avatar',
                                                             'url' => 'https://groupbanyan--partial.sandbox.file.force.com/profilephoto/005/F'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        PatchAccountAssetsAPI.patchAccountAssets();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals(false, response.get('success'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'), 'error code should be SERVER_ERROR');
    }

}
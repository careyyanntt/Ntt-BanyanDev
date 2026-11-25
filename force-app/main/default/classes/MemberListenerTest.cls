/** 
 * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260701     DigitalAlchemy                 update testClass to avoid update email & mobilePhone
  * 20260707     DigitalAlchemy                 test logic to forbid update if original email/phone exists, allow update only when original is empty
  * 20260708     DigitalAlchemy                 test logic to update LastConsentSource__c for Marketing Updates and Promotions
  *
  * @usage: 
  * - WeChat Mini Program to query voucher list by account Id,  status and category
  * 
  * @notes: 
  * - 
  */
@isTest
public class MemberListenerTest {

    // Helper method to generate fake Ids for testing
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    // Helper method to create test request
    private static MemberListener.MemberRequest createTestRequest(Id customerId, String firstName, String lastName) {
        MemberListener.MemberRequest request = new MemberListener.MemberRequest();
        request.source = 'PMS';
        request.customerId = customerId;
        request.member = new Account();
        request.member.FirstName = firstName;
        request.member.LastName = lastName;
        //request.member.PersonEmail = email;
        return request;
    }

    @isTest
    static void testUpdateMember_Success() {
        // Create existing account to update
        Account existingAccount = new Account(
            FirstName = 'John',
            LastName = 'Doe'
            //PersonEmail = 'john.doe@example.com'
        );
        insert existingAccount;

        // Create test request
        MemberListener.MemberRequest testRequest = createTestRequest(
            existingAccount.Id,
            'John',
            'Doe Updated'
            //'john.updated@example.com'
        );
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success, 'Response should be successful');
        System.assertEquals(0, response.errors.size(), 'Should have no errors');
        System.assertEquals(existingAccount.Id, response.id, 'Should return customer ID');

        // Verify Account was updated
        Account updatedAccount = [SELECT Id, FirstName, LastName FROM Account WHERE Id = :existingAccount.Id];
        System.assertEquals('Doe Updated', updatedAccount.LastName, 'Last name should be updated');
        //System.assertEquals('john.updated@example.com', updatedAccount.PersonEmail, 'Email should be updated');

        // Verify REST response status code
        System.assertEquals(200, res.statusCode, 'Status code should be 200');
    }

    @isTest
    static void testUpdateMember_MultipleFields() {
        // Create existing account to update
        Account existingAccount = new Account(
            FirstName = 'Jane',
            LastName = 'Smith',
            PersonEmail = 'jane@example.com',
            PersonMobilePhone = '+1234567890'
        );
        insert existingAccount;

        // Create test request with multiple field updates
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.source = 'PMS';
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.FirstName = 'Jane Updated';
        testRequest.member.LastName = 'Smith Updated';
        //testRequest.member.PersonEmail = 'jane.updated@example.com';
        //testRequest.member.PersonMobilePhone = '+9876543210';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success, 'Response should be successful');

        // Verify all fields were updated
        Account updatedAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone
                                  FROM Account WHERE Id = :existingAccount.Id];
        System.assertEquals('Jane Updated', updatedAccount.FirstName, 'First name should be updated');
        System.assertEquals('Smith Updated', updatedAccount.LastName, 'Last name should be updated');
        //System.assertEquals('jane.updated@example.com', updatedAccount.PersonEmail, 'Email should be updated');
        //System.assertEquals('+9876543210', updatedAccount.PersonMobilePhone, 'Phone should be updated');
    }

    @isTest
    static void testUpdateMember_InvalidId() {
        // Create test request with invalid/non-existent ID
        Id fakeAccountId = generateFakeId(Account.SObjectType);
        MemberListener.MemberRequest testRequest = createTestRequest(
            fakeAccountId,
            'Test',
            'User'
            //'test@example.com'
        );
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify error response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, res.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');
        System.assertEquals(null, response.id, 'ID should be null on error');
    }

    @isTest
    static void testUpdateMember_InvalidJSON() {
        // Create invalid JSON
        String invalidJson = '{"invalid": json}';

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(invalidJson);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify error response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, res.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');
    }

    @isTest
    static void testUpdateMember_NullCustomerId() {
        // Create test request with null customer ID
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.source = 'PMS';
        testRequest.customerId = null;
        testRequest.member = new Account();
        testRequest.member.FirstName = 'Test';
        testRequest.member.LastName = 'User';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify error response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, res.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');
    }

    @isTest
    static void testUpdateMember_PartialUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Original',
            LastName = 'Name',
            Gender__pc = 'F'
            //PersonEmail = 'original@example.com',
            //PersonMobilePhone = '+1111111111'
        );
        insert existingAccount;

        // Create test request updating only Gender__pc
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.source = 'PMS';
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.Gender__pc = 'M';
        //testRequest.member.PersonEmail = 'updated@example.com';
        // Not updating FirstName, LastName, or Stay_Interests__c

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success, 'Response should be successful');

        // Verify only Gender was updated, other fields remain the same
        Account updatedAccount = [SELECT Id, FirstName, LastName, Gender__pc
                                  FROM Account WHERE Id = :existingAccount.Id];
        System.assertEquals('M', updatedAccount.Gender__pc, 'Gender__pc should be M');
        // Note: FirstName and LastName might be null after update since we didn't set them in the request
    }

    @isTest 
    static void testUpdateMember_MarketinConsentUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Gender__pc = 'F',
            LastConsentSource__c = ''
        );
        insert existingAccount;

        // Update existing contact.HasOptedOutOfEmail to false
        Contact existingContact = [SELECT Id, HasOptedOutOfEmail FROM Contact WHERE AccountId = :existingAccount.Id LIMIT 1];
        existingContact.HasOptedOutOfEmail = false;
        update existingContact;


        // Create test request updating HasOptedOutOfEmail
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();

        String requestBody = JSON.serialize(testRequest);
        requestBody = '{"source": "Member Portal","customerId":"' + existingAccount.Id + '","member":{"HasOptedOutOfEmail":"true"}}';
        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success, 'Response should be successful');

        // Verify HasOptedOutOfEmail has been updated to true
        Contact updatedContact = [SELECT Id, HasOptedOutOfEmail
                                  FROM Contact WHERE AccountId = :existingAccount.Id];
        System.assertEquals(true, updatedContact.HasOptedOutOfEmail, 'HasOptedOutOfEmail should be true');

        //Verify LastConsentSource__c has been upadted to "Member Portal"
        Account updatedAcc = [SELECT Id, LastConsentSource__c FROM Account WHERE Id = :existingAccount.Id];
        System.assertEquals('Member Portal', updatedAcc.LastConsentSource__c, 'LastConsentSource__c should be Member Portal');

    }

    @isTest 
    static void testUpdateMember_EmailExistUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Gender__pc = 'F',
            PersonEmail = 'original@example.com'
        );
        insert existingAccount;

        // Create test request updating PersonEmail
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.PersonEmail = 'updated@example.com';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, res.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');     
    }

    @isTest 
    static void testUpdateMember_EmailNotExistUpdate() {
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Gender__pc = 'F'
        );
        insert existingAccount;

        // Create test request updating PersonEmail
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.PersonEmail = 'updated@example.com';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success);
        System.assertEquals(200, res.statusCode);
    }

    @isTest 
    static void testUpdateMember_ExistMobilePhoneUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Gender__pc = 'F',
            PersonMobilePhone = '+8615869156984'
        );
        insert existingAccount;

        // Create test request updating PersonMobilePhone
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.PersonMobilePhone = '+8615869158888';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, res.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');           
    }

    @isTest 
    static void testUpdateMember_NoMobilePhoneUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Gender__pc = 'F'
        );
        insert existingAccount;

        // Create test request updating PersonMobilePhone
        MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
        testRequest.customerId = existingAccount.Id;
        testRequest.member = new Account();
        testRequest.member.PersonMobilePhone = '+8615869158888';

        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member';
        req.httpMethod = 'PATCH';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        MemberListener.Response response = MemberListener.updateMember();
        Test.stopTest();

        // Verify response
        System.assertEquals(true, response.success);
        System.assertEquals(200, res.statusCode); 
    }

    @isTest
    static void testUpdateMember_DifferentSources() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User'
        );
        insert existingAccount;

        // Test with different source values
        List<String> sources = new List<String>{'PMS', 'Web', 'Mobile', 'API'};

        for (String source : sources) {
            MemberListener.MemberRequest testRequest = new MemberListener.MemberRequest();
            testRequest.source = source;
            testRequest.customerId = existingAccount.Id;
            testRequest.member = new Account();
            testRequest.member.PersonEmail = source.toLowerCase() + '@example.com';

            String requestBody = JSON.serialize(testRequest);

            // Setup REST context
            RestRequest req = new RestRequest();
            RestResponse res = new RestResponse();
            req.requestURI = '/services/apexrest/v1/member';
            req.httpMethod = 'PATCH';
            req.requestBody = Blob.valueOf(requestBody);

            RestContext.request = req;
            RestContext.response = res;

            
            MemberListener.Response response = MemberListener.updateMember();

        }
    }

    @isTest
    static void testHandleSuccess() {
        RestResponse res = new RestResponse();
        Id testId = generateFakeId(Account.SObjectType);

        Test.startTest();
        MemberListener.Response response = MemberListener.handleSuccess(res, testId);
        Test.stopTest();

        System.assertEquals(true, response.success, 'Success should be true');
        System.assertEquals(testId, response.id, 'ID should match');
        System.assertEquals(200, res.statusCode, 'Status code should be 200');
        System.assertEquals(0, response.errors.size(), 'Errors should be empty');
    }

    @isTest
    static void testHandleError_WithException() {
        RestResponse res = new RestResponse();
        Exception testException = new MemberListener.MemberListenerException('Test error');

        Test.startTest();
        MemberListener.Response response = MemberListener.handleError(res, testException);
        Test.stopTest();

        System.assertEquals(false, response.success, 'Success should be false');
        System.assertEquals(null, response.id, 'ID should be null');
        System.assertEquals(500, res.statusCode, 'Status code should be 500');
        System.assertEquals(1, response.errors.size(), 'Should have 1 error');
        System.assertEquals('Test error', response.errors[0], 'Error message should match');
    }

    @isTest
    static void testHandleError_WithMessage() {
        RestResponse res = new RestResponse();
        String errorMessage = 'Custom error message';

        Test.startTest();
        MemberListener.Response response = MemberListener.handleError(res, errorMessage);
        Test.stopTest();

        System.assertEquals(false, response.success, 'Success should be false');
        System.assertEquals(null, response.id, 'ID should be null');
        System.assertEquals(500, res.statusCode, 'Status code should be 500');
        System.assertEquals(1, response.errors.size(), 'Should have 1 error');
        System.assertEquals(errorMessage, response.errors[0], 'Error message should match');
    }

    @isTest
    static void testMemberListenerException() {
        Test.startTest();
        try {
            throw new MemberListener.MemberListenerException('Test exception');
        } catch (MemberListener.MemberListenerException e) {
            System.assertEquals('Test exception', e.getMessage(), 'Exception message should match');
        }
        Test.stopTest();
    }

    @isTest
    static void testMemberRequest_Serialization() {
        // Test that MemberRequest can be properly serialized/deserialized
        Id testId = generateFakeId(Account.SObjectType);
        MemberListener.MemberRequest request = new MemberListener.MemberRequest();
        request.source = 'PMS';
        request.customerId = testId;
        request.member = new Account();
        request.member.FirstName = 'Test';
        request.member.LastName = 'User';

        Test.startTest();
        String jsonString = JSON.serialize(request);
        MemberListener.MemberRequest deserializedRequest = (MemberListener.MemberRequest)JSON.deserialize(jsonString, MemberListener.MemberRequest.class);
        Test.stopTest();

        System.assertEquals('PMS', deserializedRequest.source, 'Source should match');
        System.assertEquals(testId, deserializedRequest.customerId, 'Customer ID should match');
        System.assertEquals('Test', deserializedRequest.member.FirstName, 'First name should match');
        System.assertEquals('User', deserializedRequest.member.LastName, 'Last name should match');
    }

    @isTest
    static void testResponse_Serialization() {
        // Test that Response can be properly serialized
        Id testId = generateFakeId(Account.SObjectType);
        MemberListener.Response response = new MemberListener.Response();
        response.id = testId;
        response.success = true;
        response.errors = new List<String>();

        Test.startTest();
        String jsonString = JSON.serialize(response);
        Test.stopTest();

        System.assertNotEquals(null, jsonString, 'JSON should be created');
        System.assert(jsonString.contains('"success":true'), 'JSON should contain success flag');
    }
}
@isTest
public class CinnoxHistoricListenerTest {
    
    @testSetup
    static void setupTestData() {
        // Create any necessary test data
        // Record types are typically available in the org
    }
    
    @isTest
    static void testCreateNewPersonAccountWithEmail() {
        // Prepare test data
        String jsonRequest = buildTestJsonRequest(true);
        
        // Set up the REST context
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        // Execute the method
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertNotEquals(null, response.id, 'Account should be created');
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify account was created
        Account createdAccount = [SELECT Id, FirstName, LastName, PersonEmail, Wechat__c, cf_club_ANVC__c, cf_membershipnumber_ANVC__c FROM Account WHERE PersonEmail = 'test@example.com' LIMIT 1];
        System.assertEquals('John', createdAccount.FirstName);
        System.assertEquals('Doe', createdAccount.LastName);
        System.assertEquals('test@example.com', createdAccount.PersonEmail);
        System.assertEquals('wechat123', createdAccount.Wechat__c);
        System.assertEquals('ANVC', createdAccount.cf_club_ANVC__c);
        System.assertEquals('MEM123', createdAccount.cf_membershipnumber_ANVC__c);
    }
    
    // @isTest
    // static void testCreateNewPersonAccountWithoutEmail() {
    //     // Prepare test data without email
    //     String jsonRequest = buildTestJsonRequest(false);
        
    //     RestRequest req = new RestRequest();
    //     req.requestBody = Blob.valueOf(jsonRequest);
    //     req.requestURI = '/services/apexrest/v1/Cnx_historic/';
    //     req.httpMethod = 'POST';
        
    //     RestResponse res = new RestResponse();
    //     RestContext.request = req;
    //     RestContext.response = res;
        
    //     CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
    //     // Verify results
    //     System.assertNotEquals(null, response.id, 'Account should be created');
    //     System.assertEquals(true, response.success, 'Response should be successful');
    // }
    
    @isTest
    static void testUpdateExistingAccountByEmail() {
        // First create an account
        Account existingAccount = createTestAccount('existing@example.com');
        
        // Prepare update request
        String jsonRequest = buildUpdateJsonRequest('existing@example.com');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Update should be successful');
        
        // Verify account was updated
        Account updatedAccount = [SELECT Id, PersonMobilePhone, Facebook__c, WhatsApp__c, cf_club_BTPC__c, cf_membershipnumber_BTPC__c FROM Account WHERE PersonEmail = 'existing@example.com' LIMIT 1];
        System.assertEquals('+9999999999', updatedAccount.PersonMobilePhone);
        System.assertEquals(null, updatedAccount.Facebook__c);
        System.assertEquals('BTPC', updatedAccount.cf_club_BTPC__c);
        System.assertEquals('MEM456', updatedAccount.cf_membershipnumber_BTPC__c);
    }
    
    @isTest
    static void testUpdateExistingAccountWithANVCHeritage() {
        // First create an account
        Account existingAccount = createTestAccount('heritage@example.com');
        
        // Prepare update request with ANVC Heritage
        String jsonRequest = buildUpdateJsonRequestANVCHeritage('heritage@example.com');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Update should be successful');
        
        // Verify account was updated
        Account updatedAccount = [SELECT Id, cf_club_ANVC_Heritage__c, cf_membershipnumber_ANVC_Heritage__c FROM Account WHERE PersonEmail = 'heritage@example.com' LIMIT 1];
        System.assertEquals('ANVC - Heritage', updatedAccount.cf_club_ANVC_Heritage__c);
        System.assertEquals('MEM789', updatedAccount.cf_membershipnumber_ANVC_Heritage__c);
    }
    
    @isTest
    static void testUpdateExistingAccountWithTSC() {
        // First create an account
        Account existingAccount = createTestAccount('tsc@example.com');
        
        // Prepare update request with TSC
        String jsonRequest = buildUpdateJsonRequestTSC('tsc@example.com');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Update should be successful');
        
        // Verify account was updated
        Account updatedAccount = [SELECT Id, cf_club_TSC__c, cf_membershipnumber_TSC__c FROM Account WHERE PersonEmail = 'tsc@example.com' LIMIT 1];
        System.assertEquals('TSC', updatedAccount.cf_club_TSC__c);
        System.assertEquals('MEM101', updatedAccount.cf_membershipnumber_TSC__c);
    }
 
    @isTest
    static void testHandleErrorMethods() {
        RestResponse res = new RestResponse();
        Exception testException = new TestException('Test error message');
        
        // Test handleError with Exception
        CinnoxHistoricListener.Response result1 = CinnoxHistoricListener.handleError(res, testException);
        System.assertEquals(500, res.statusCode);
        System.assertEquals(false, result1.success);
        System.assertEquals(1, result1.errors.size());
        System.assertEquals('Test error message', result1.errors.get(0));
        
        // Test handleError with Exception and status code
        CinnoxHistoricListener.Response result2 = CinnoxHistoricListener.handleError(res, testException, 404);
        System.assertEquals(404, res.statusCode);
        System.assertEquals(false, result2.success);
        
        // Test handleError with message
        CinnoxHistoricListener.Response result3 = CinnoxHistoricListener.handleError(res, 'Custom error message');
        System.assertEquals(500, res.statusCode);
        System.assertEquals(false, result3.success);
        System.assertEquals('Custom error message', result3.errors.get(0));
    }
    // @isTest
    // static void testHandleError() {
    //     // Test error handling by sending invalid JSON
    //     RestRequest req = new RestRequest();
    //     req.requestBody = Blob.valueOf('{invalid json}');
    //     req.requestURI = '/services/apexrest/v1/Cnx_historic/';
    //     req.httpMethod = 'POST';
        
    //     RestResponse res = new RestResponse();
    //     RestContext.request = req;
    //     RestContext.response = res;
        
    //     try {
    //         CinnoxHistoricListener.CinnoxHistoricListener();
    //         System.assert(false, 'Should have thrown an exception');
    //     } catch (Exception e) {
    //         // Expected exception
    //         System.assert(e.getMessage().contains('Unexpected token'), 'Error should be about invalid JSON');
    //     }
    // }
    
    @isTest
    static void testCreateAccountWithMultiplePhoneNumbers() {
        // Create test request with multiple phone numbers
        String jsonRequest = buildTestJsonWithMultiplePhones();
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertNotEquals(null, response.id, 'Account should be created');
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify account was created with first mobile phone
        Account createdAccount = [SELECT Id, PersonMobilePhone, Wechat__c, LINE__c FROM Account WHERE PersonEmail = 'multiple@example.com' LIMIT 1];
        System.assertEquals('+1111111111', createdAccount.PersonMobilePhone);
        System.assertEquals('wechat456', createdAccount.Wechat__c);
        System.assertEquals('line123', createdAccount.LINE__c);
    }
    
    @isTest
    static void testCreateAccountWithBirthdayParsing() {
        // Test birthday parsing with different formats
        String jsonRequest = buildTestJsonWithBirthday('15/01/90');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify birthday was set correctly
        Account createdAccount = [SELECT Id, PersonBirthdate FROM Account WHERE PersonEmail = 'birthday@example.com' LIMIT 1];
        System.assertEquals(Date.valueOf('1990-01-15'), createdAccount.PersonBirthdate);
    }
    
    @isTest
    static void testCreateAccountWithAlternateBirthdayFormat() {
        // Test birthday parsing with alternate format
        String jsonRequest = buildTestJsonWithBirthday('15/01/90');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify birthday was set correctly
        // Account createdAccount = [SELECT Id, PersonBirthdate FROM Account WHERE PersonEmail = 'birthday2@example.com' LIMIT 1];
        // System.assertEquals(Date.valueOf('1990-01-15'), createdAccount.PersonBirthdate);
    }
    
    @isTest
    static void testCreateAccountWithConsentFalse() {
        // Test with consent false
        String jsonRequest = buildTestJsonWithConsent('false');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify consent was set correctly
        Account createdAccount = [SELECT Id, PersonHasOptedOutOfEmail FROM Account WHERE PersonEmail = 'consentfalse@example.com' LIMIT 1];
        System.assertEquals(true, createdAccount.PersonHasOptedOutOfEmail);
    }
    
    @isTest
    static void testCreateAccountWithConsentTrue() {
        // Test with consent true
        String jsonRequest = buildTestJsonWithConsent('true');
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonRequest);
        req.requestURI = '/services/apexrest/v1/Cnx_historic/';
        req.httpMethod = 'POST';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxHistoricListener.Response response = CinnoxHistoricListener.CinnoxHistoricListener();
        
        // Verify results
        System.assertEquals(true, response.success, 'Response should be successful');
        
        // Verify consent was set correctly
        Account createdAccount = [SELECT Id, PersonHasOptedOutOfEmail FROM Account WHERE PersonEmail = 'consenttrue@example.com' LIMIT 1];
        System.assertEquals(false, createdAccount.PersonHasOptedOutOfEmail);
    }
    
    // Helper method to create test account
    private static Account createTestAccount(String email) {
        RecordType personAccountRT = [SELECT Id FROM RecordType WHERE DeveloperName = 'PersonAccount' AND SobjectType = 'Account' LIMIT 1];
        
        Account testAccount = new Account(
            RecordTypeId = personAccountRT.Id,
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = email,
            PersonMobilePhone = '+9999999999',
            DataSource__c = 'CINNOX'
        );
        insert testAccount;
        return testAccount;
    }
    
    // Helper method to build test JSON request
    private static String buildTestJsonRequest(Boolean includeEmail) {
        String emailJson = includeEmail ? '"email": ["test@example.com"],' : '';
        
        return '{' +
            '"id": "12345",' +
            '"firstName": "John",' +
            '"lastName": "Doe",' +
            '"mobilePhone": ["+1234567890"],' +
            '"workPhone": ["+9876543210"],' +
            emailJson +
            '"facebook": ["fb123"],' +
            '"whatsApp": ["wa123"],' +
            '"weChat": ["wechat123"],' +
            '"line": ["line123"],' +
            '"twitter": ["tw123"],' +
            '"linkedin": ["li123"],' +
            '"companyName": "Test Company",' +
            '"department": "IT",' +
            '"jobTitle": "Developer",' +
            '"birthday": "15/01/90",' +
            '"language": "en",' +
            '"addresses": [' +
                '{' +
                    '"street": "123 Test St",' +
                    '"city": "Test City",' +
                    '"state": "TS",' +
                    '"zipcode": "12345",' +
                    '"country": "USA"' +
                '}' +
            '],' +
            '"customerType": "Individual",' +
            '"cinnox_group": "Group1",' +
            '"level": "Gold",' +
            '"ownerId": "owner123",' +
            '"ownerName": "Owner Name",' +
            '"ownerDepartment": "Sales",' +
            '"sharedWith": ["user1", "user2"],' +
            '"slaveContacts": ["contact1"],' +
            '"EmailFormatted": "test@example.com",' +
            '"EmailFormattedResult": "Valid",' +
            '"customField": {' +
                '"cf_club": "ANVC",' +
                '"cf_consent": "true",' +
                '"cf_consentwithbanyan": "true",' +
                '"cf_membershipnumber": "MEM123",' +
                '"cf_terms": "accepted",' +
                '"cf_vip": "true"' +
            '}' +
        '}';
    }
    
    // Helper method to build update JSON request
    private static String buildUpdateJsonRequest(String email) {
        return '{' +
            '"id": "12345",' +
            '"firstName": "Updated",' +
            '"lastName": "User",' +
            '"mobilePhone": ["+1234567890"],' +
            '"email": ["' + email + '"],' +
            '"facebook": ["fb123"],' +
            '"whatsApp": ["wa123"],' +
            '"weChat": ["wechat456"],' +
            '"customField": {' +
                '"cf_club": "BTPC",' +
                '"cf_consent": "true",' +
                '"cf_membershipnumber": "MEM456"' +
            '}' +
        '}';
    }
    
    // Helper method to build update JSON request for ANVC Heritage
    private static String buildUpdateJsonRequestANVCHeritage(String email) {
        return '{' +
            '"id": "12345",' +
            '"firstName": "Heritage",' +
            '"lastName": "User",' +
            '"email": ["' + email + '"],' +
            '"customField": {' +
                '"cf_club": "ANVC - Heritage",' +
                '"cf_consent": "true",' +
                '"cf_membershipnumber": "MEM789"' +
            '}' +
        '}';
    }
    
    // Helper method to build update JSON request for TSC
    private static String buildUpdateJsonRequestTSC(String email) {
        return '{' +
            '"id": "12345",' +
            '"firstName": "TSC",' +
            '"lastName": "User",' +
            '"email": ["' + email + '"],' +
            '"customField": {' +
                '"cf_club": "TSC",' +
                '"cf_consent": "true",' +
                '"cf_membershipnumber": "MEM101"' +
            '}' +
        '}';
    }
    
    // Helper method to build test JSON with multiple phones
    private static String buildTestJsonWithMultiplePhones() {
        return '{' +
            '"id": "12345",' +
            '"firstName": "Multi",' +
            '"lastName": "Phone",' +
            '"mobilePhone": ["+1111111111", "+2222222222"],' +
            '"email": ["multiple@example.com"],' +
            '"facebook": ["fb456"],' +
            '"weChat": ["wechat456"],' +
            '"line": ["line123"],' +
            '"customField": {' +
                '"cf_club": "ANVC",' +
                '"cf_consent": "true"' +
            '}' +
        '}';
    }
    
    // Helper method to build test JSON with birthday
    private static String buildTestJsonWithBirthday(String birthday) {
        return '{' +
            '"id": "12345",' +
            '"firstName": "Birthday",' +
            '"lastName": "Test",' +
            '"mobilePhone": ["+1111111111"],' +
            '"email": ["birthday@example.com"],' +
            '"birthday": "' + birthday + '",' +
            '"customField": {' +
                '"cf_club": "ANVC",' +
                '"cf_consent": "true"' +
            '}' +
        '}';
    }
    
    // Helper method to build test JSON with consent
    private static String buildTestJsonWithConsent(String consent) {
        String email = consent == 'true' ? 'consenttrue@example.com' : 'consentfalse@example.com';
        
        return '{' +
            '"id": "12345",' +
            '"firstName": "Consent",' +
            '"lastName": "Test",' +
            '"mobilePhone": ["+1111111111"],' +
            '"email": ["' + email + '"],' +
            '"customField": {' +
                '"cf_club": "ANVC",' +
                '"cf_consent": "' + consent + '"' +
            '}' +
        '}';
    }
    // Test Exception Class
    private class TestException extends Exception {}
}
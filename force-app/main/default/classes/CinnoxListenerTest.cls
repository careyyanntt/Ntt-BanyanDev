@isTest
public class CinnoxListenerTest {
    // 辅助方法：模拟 RestContext 请求环境
    private static void setMockRestContext(String jsonBody) {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        
        req.requestURI = '/services/apexrest/v1/Cnx/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        
        RestContext.request = req;
        RestContext.response = res;
    }
    
    @testSetup
    static void setupTestData() {
        // Create test RecordTypes if needed
        // No specific test data needed for setup
    }
    
    @isTest
    static void testNewAccountCreationWithAllFields() {
        // Create test request body
        String jsonBody = buildTestAccountRequest(true);
        
        // Mock RestContext
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        // Execute
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        // Assertions
        System.assert(result.success, 'Response should be successful');
        System.assertNotEquals(null, result.id, 'Should return an Account ID');
        
        // Verify account was created correctly
        Account createdAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, 
                                 Facebook__c, WhatsApp__c, Wechat__c, LINE__c, Twitter__c, LinkedIn__c,
                                 PersonTitle, PersonBirthdate, Language__pc, PersonMailingStreet,
                                 PersonMailingCity, PersonMailingState, PersonMailingPostalCode,
                                 PersonMailingCountry, PersonHasOptedOutOfEmail, cf_club_ANVC__c,
                                 cf_membershipnumber_ANVC__c, DataSource__c
                                 FROM Account WHERE Id = :result.id];
        
        System.assertEquals('John', createdAccount.FirstName);
        System.assertEquals('Doe', createdAccount.LastName);
        System.assertEquals('john.doe@test.com', createdAccount.PersonEmail);
        System.assertEquals('+1234567890', createdAccount.PersonMobilePhone);
        System.assertEquals('facebook123', createdAccount.Facebook__c);
        System.assertEquals('whatsapp123', createdAccount.WhatsApp__c);
        System.assertEquals('wechat123', createdAccount.Wechat__c);
        System.assertEquals('line123', createdAccount.LINE__c);
        System.assertEquals('twitter123', createdAccount.Twitter__c);
        System.assertEquals('linkedin123', createdAccount.LinkedIn__c);
        System.assertEquals('Software Engineer', createdAccount.PersonTitle);
        System.assertEquals(Date.newInstance(1990, 1, 15), createdAccount.PersonBirthdate);
        System.assertEquals('en_US', createdAccount.Language__pc);
        System.assertEquals('123 Main St', createdAccount.PersonMailingStreet);
        System.assertEquals('New York', createdAccount.PersonMailingCity);
        System.assertEquals('NY', createdAccount.PersonMailingState);
        System.assertEquals('10001', createdAccount.PersonMailingPostalCode);
        System.assertEquals('USA', createdAccount.PersonMailingCountry);
        System.assertEquals(false, createdAccount.PersonHasOptedOutOfEmail);
        System.assertEquals('ANVC', createdAccount.cf_club_ANVC__c);
        System.assertEquals('MEM123', createdAccount.cf_membershipnumber_ANVC__c);
        System.assertEquals('CINNOX', createdAccount.DataSource__c);
    }
    
    @isTest
    static void testExistingAccountUpdate() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Jane',
            LastName = 'Smith',
            PersonEmail = 'jane.smith@test.com',
            RecordTypeId = getPersonAccountRecordTypeId()
        );
        insert existingAccount;
        
        // Build update request
        String jsonBody = buildUpdateAccountRequest(existingAccount.PersonEmail);
        
        // Mock RestContext
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        // Execute
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        // Assertions
        System.assert(result.success, 'Response should be successful');
        System.assertEquals(existingAccount.Id, result.id);
        
        // Verify account was updated correctly
        Account updatedAccount = [SELECT Id, FirstName, LastName, PersonEmail, Facebook__c, 
                                 WhatsApp__c, Wechat__c, LINE__c, Twitter__c, LinkedIn__c,
                                 cf_club_BTPC__c, cf_membershipnumber_BTPC__c
                                 FROM Account WHERE Id = :existingAccount.Id];
        
        System.assertEquals('facebook456', updatedAccount.Facebook__c);
        System.assertEquals('whatsapp456', updatedAccount.WhatsApp__c);
        System.assertEquals('wechat456', updatedAccount.Wechat__c);
        System.assertEquals('line456', updatedAccount.LINE__c);
        System.assertEquals('twitter456', updatedAccount.Twitter__c);
        System.assertEquals('linkedin456', updatedAccount.LinkedIn__c);
        System.assertEquals('BTPC', updatedAccount.cf_club_BTPC__c);
        System.assertEquals('MEM456', updatedAccount.cf_membershipnumber_BTPC__c);
    }
    
    @isTest
    static void testNewAccountWithAllClubTypes() {
        List<String> clubs = new List<String>{'ANVC', 'ANVC - Heritage', 'BTPC', 'TSC', 'None of Above'};
        
        for (String club : clubs) {
            Account newAccount = createAccountWithClub(club);
            System.assertNotEquals(null, newAccount.Id, 'Account should be created for club: ' + club);
            
            // Verify the correct fields are populated
            Account verifyAccount = [SELECT Id, cf_club_ANVC__c, cf_club_ANVC_Heritage__c, 
                                    cf_club_BTPC__c, cf_club_TSC__c,
                                    cf_membershipnumber_ANVC__c, cf_membershipnumber_ANVC_Heritage__c,
                                    cf_membershipnumber_BTPC__c, cf_membershipnumber_TSC__c
                                    FROM Account WHERE Id = :newAccount.Id];
            
            if (club == 'ANVC') {
                System.assertEquals('ANVC', verifyAccount.cf_club_ANVC__c);
                // System.assertEquals('', verifyAccount.cf_club_ANVC_Heritage__c);
                System.assertEquals(null, verifyAccount.cf_club_BTPC__c);
                System.assertEquals(null, verifyAccount.cf_club_TSC__c);
                System.assertEquals('MEM123', verifyAccount.cf_membershipnumber_ANVC__c);
            } else if (club == 'ANVC - Heritage') {
                System.assertEquals(null, verifyAccount.cf_club_ANVC__c);
                System.assertEquals('ANVC - Heritage', verifyAccount.cf_club_ANVC_Heritage__c);
                System.assertEquals(null, verifyAccount.cf_club_BTPC__c);
                System.assertEquals(null, verifyAccount.cf_club_TSC__c);
                System.assertEquals('MEM123', verifyAccount.cf_membershipnumber_ANVC_Heritage__c);
            } else if (club == 'BTPC') {
                System.assertEquals(null, verifyAccount.cf_club_ANVC__c);
                System.assertEquals(null, verifyAccount.cf_club_ANVC_Heritage__c);
                System.assertEquals('BTPC', verifyAccount.cf_club_BTPC__c);
                System.assertEquals(null, verifyAccount.cf_club_TSC__c);
                System.assertEquals('MEM123', verifyAccount.cf_membershipnumber_BTPC__c);
            } else if (club == 'TSC') {
                System.assertEquals(null, verifyAccount.cf_club_ANVC__c);
                System.assertEquals(null, verifyAccount.cf_club_ANVC_Heritage__c);
                System.assertEquals(null, verifyAccount.cf_club_BTPC__c);
                System.assertEquals('TSC', verifyAccount.cf_club_TSC__c);
                System.assertEquals('MEM123', verifyAccount.cf_membershipnumber_TSC__c);
            } else {
                System.assertEquals(null, verifyAccount.cf_club_ANVC__c);
                System.assertEquals(null, verifyAccount.cf_club_ANVC_Heritage__c);
                System.assertEquals(null, verifyAccount.cf_club_BTPC__c);
                System.assertEquals(null, verifyAccount.cf_club_TSC__c);
                System.assertEquals(null, verifyAccount.cf_membershipnumber_ANVC__c);
            }
        }
    }
    
    @isTest
    static void testNewAccountWithOptOut() {
        String jsonBody = buildTestAccountRequest(false);
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        System.assert(result.success);
        
        Account createdAccount = [SELECT Id, PersonHasOptedOutOfEmail FROM Account WHERE Id = :result.id];
        System.assertEquals(true, createdAccount.PersonHasOptedOutOfEmail);
    }
    
    @isTest
    static void testNewAccountWithEmailFormattedFields() {
        String jsonBody = buildTestAccountRequest(true);
        // We need to modify the JSON to include EmailFormatted fields
        // For simplicity, we'll test this scenario separately
        
        // Create a custom JSON with EmailFormatted fields
        String customJson = '{"firstName":"John","lastName":"Doe","email":["john.doe@test.com"],' +
                           '"EmailFormatted":"John Doe <john.doe@test.com>",' +
                           '"EmailFormattedResult":"john.doe@test.com",' +
                           '"mobilePhone":["+1234567890"],' +
                           '"customField":{"cf_club":"ANVC","cf_membershipnumber":"MEM123","cf_consent":"true"}}';
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(customJson);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        System.assert(result.success);
        
        Account createdAccount = [SELECT Id, EmailFormatted__c, EmailFormattedResult__c FROM Account WHERE Id = :result.id];
        System.assertEquals('John Doe <john.doe@test.com>', createdAccount.EmailFormatted__c);
        System.assertEquals('john.doe@test.com', createdAccount.EmailFormattedResult__c);
    }
    
    @isTest
    static void testNoAccountFound() {
        // Try to update a non-existent account
        String jsonBody = '{"email":["nonexistent@test.com"],"firstName":"Test","lastName":"User"}';
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        // Should create a new account
        System.assert(result.success);
        System.assertNotEquals(null, result.id);
        
        Account newAccount = [SELECT Id, FirstName, LastName, PersonEmail FROM Account WHERE Id = :result.id];
        System.assertEquals('Test', newAccount.FirstName);
        System.assertEquals('User', newAccount.LastName);
        System.assertEquals('nonexistent@test.com', newAccount.PersonEmail);
    }
    
    @isTest
    static void testInvalidBirthdayYear() {
        String jsonBody = '{"firstName":"Test","lastName":"User","email":["test@test.com"],' +
                         '"birthday":"19bjkjbjkbj:00Z"}';
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        System.assert(result.success);
        
        Account createdAccount = [SELECT Id, PersonBirthdate FROM Account WHERE Id = :result.id];
        System.assertEquals(null, createdAccount.PersonBirthdate);
    }
    
    @isTest
    static void testExistingAccountUpdateWithNoneOfAbove() {
        // Create existing account with club values
        Account existingAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'test.user@test.com',
            cf_club_ANVC__c = 'ANVC',
            cf_membershipnumber_ANVC__c = 'MEM123',
            RecordTypeId = getPersonAccountRecordTypeId()
        );
        insert existingAccount;
        
        // Update to None of Above
        String jsonBody = '{"email":["test.user@test.com"],' +
                         '"customField":{"cf_club":"None of Above"}}';
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        Test.startTest();
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        Test.stopTest();
        
        System.assert(result.success);
        
        Account updatedAccount = [SELECT Id, cf_club_ANVC__c, cf_membershipnumber_ANVC__c, 
                                 cf_club_BTPC__c, cf_membershipnumber_BTPC__c,
                                 cf_club_TSC__c, cf_membershipnumber_TSC__c,
                                 cf_club_ANVC_Heritage__c, cf_membershipnumber_ANVC_Heritage__c
                                 FROM Account WHERE Id = :existingAccount.Id];
        
        // System.assertEquals('', updatedAccount.cf_club_ANVC__c);
        System.assertEquals(null, updatedAccount.cf_membershipnumber_ANVC__c);
        System.assertEquals(null, updatedAccount.cf_club_BTPC__c);
        System.assertEquals(null, updatedAccount.cf_membershipnumber_BTPC__c);
        System.assertEquals(null, updatedAccount.cf_club_TSC__c);
        System.assertEquals(null, updatedAccount.cf_membershipnumber_TSC__c);
        System.assertEquals(null, updatedAccount.cf_club_ANVC_Heritage__c);
        System.assertEquals(null, updatedAccount.cf_membershipnumber_ANVC_Heritage__c);
    }
    
    @isTest
    static void testHandleErrorMethods() {
        RestResponse res = new RestResponse();
        Exception testException = new TestException('Test error message');
        
        // Test handleError with Exception
        CinnoxListener.Response result1 = CinnoxListener.handleError(res, testException);
        System.assertEquals(500, res.statusCode);
        System.assertEquals(false, result1.success);
        System.assertEquals(1, result1.errors.size());
        System.assertEquals('Test error message', result1.errors.get(0));
        
        // Test handleError with Exception and status code
        CinnoxListener.Response result2 = CinnoxListener.handleError(res, testException, 404);
        System.assertEquals(404, res.statusCode);
        System.assertEquals(false, result2.success);
        
        // Test handleError with message
        CinnoxListener.Response result3 = CinnoxListener.handleError(res, 'Custom error message');
        System.assertEquals(500, res.statusCode);
        System.assertEquals(false, result3.success);
        System.assertEquals('Custom error message', result3.errors.get(0));
    }
    
    // Helper Methods
    private static Id getPersonAccountRecordTypeId() {
        return Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
    }
    
    private static String buildTestAccountRequest(Boolean withConsent) {
        String consent = withConsent ? 'true' : 'false';
        return '{"id":"test123","firstName":"John","lastName":"Doe",' +
               '"mobilePhone":["+1234567890"],' +
               '"workPhone":["+1987654321"],' +
               '"homePhone":["+1122334455"],' +
               '"otherPhone":["+15556667777"],' +
               '"email":["john.doe@test.com"],' +
               '"personalEmail":["john.doe.personal@test.com"],' +
               '"otherEmail":["john.doe.other@test.com"],' +
               '"facebook":["facebook123"],' +
               '"whatsApp":["whatsapp123"],' +
               '"weChat":["wechat123"],' +
               '"line":["line123"],' +
               '"twitter":["twitter123"],' +
               '"linkedin":["linkedin123"],' +
               '"googlebiz":["google123"],' +
               '"woztellwhatsapp":["woztellwa123"],' +
               '"woztellfacebook":["woztellfb123"],' +
               '"woztellinstagram":["woztellig123"],' +
               '"companyName":"Test Company",' +
               '"department":"Engineering",' +
               '"jobTitle":"Software Engineer",' +
               '"birthday":"1990-01-15T00:00:00Z",' +
               '"language":"en_US",' +
               '"addresses":[{"street":"123 Main St","city":"New York","state":"NY","zipcode":"10001","country":"USA"}],' +
               '"customerType":"Premium",' +
               '"cinnox_group":"Group1",' +
               '"level":"Gold",' +
               '"ownerId":"005XXXXXXXXXXXXXXX",' +
               '"ownerName":"Test Owner",' +
               '"ownerDepartment":"Sales",' +
               '"sharedWith":["user1@test.com","user2@test.com"],' +
               '"slaveContacts":["contact1@test.com","contact2@test.com"],' +
               '"customField":{"cf_club":"ANVC","cf_consent":"' + consent + '","cf_consentwithbanyan":"true",' +
               '"cf_membershipnumber":"MEM123","cf_terms":"true","cf_vip":"true"}}';
    }
    
    private static String buildUpdateAccountRequest(String email) {
        return '{"email":["' + email + '"],' +
               '"facebook":["facebook456"],' +
               '"whatsApp":["whatsapp456"],' +
               '"weChat":["wechat456"],' +
               '"line":["line456"],' +
               '"twitter":["twitter456"],' +
               '"linkedin":["linkedin456"],' +
               '"customField":{"cf_club":"BTPC","cf_membershipnumber":"MEM456","cf_consent":"true"}}';
    }
    
    private static Account createAccountWithClub(String club) {
        String jsonBody = '{"firstName":"Test","lastName":"User","email":["test' + 
                          club.replace(' ', '').replace('-', '') + '@test.com"],' +
                          '"customField":{"cf_club":"' + club + '","cf_membershipnumber":"MEM123","cf_consent":"true"}}';
        
        RestRequest req = new RestRequest();
        req.requestBody = Blob.valueOf(jsonBody);
        req.httpMethod = 'POST';
        req.requestURI = '/v1/Cnx/';
        
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        
        CinnoxListener.Response result = CinnoxListener.CinnoxListener();
        return [SELECT Id FROM Account WHERE Id = :result.id];
    }
    
    // Test Exception Class
    private class TestException extends Exception {}
}
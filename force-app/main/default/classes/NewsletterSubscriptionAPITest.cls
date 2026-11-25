/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-30:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class NewsletterSubscriptionAPITest {

    @isTest 
    static void testNewsletterSubscriptionAPI_MissRequestBody() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.requestBody = Blob.valueOf('');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        NewsletterSubscriptionAPI.NewsletterSubscription();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_BODY', err.get('code'));
    }

    @isTest 
    static void testNewsletterSubscriptionAPI_MissEmailParam() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'email' => ''});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        NewsletterSubscriptionAPI.NewsletterSubscription();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_EMAIL', err.get('code'));
    }

    @isTest
    static void testNewsletterSubscriptionAPI_NoContactNoAccount() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'email' => 'test_no_contact@example.com'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        NewsletterSubscriptionAPI.NewsletterSubscription();
        Test.stopTest();

        String jsonStr = req.requestBody.toString();
        Map<String, Object> reqBody = (Map<String, Object>)JSON.deserializeUntyped(jsonStr);
        String testEmail = (String)reqBody.get('email');

        List<Account> acc = [
            SELECT Id, FirstName, LastName, PersonEmail, LastConsentSource__c, IsPersonAccount
            FROM Account
            WHERE PersonEmail = :testEmail
              AND IsPersonAccount = true
            LIMIT 1
        ];
        System.assertEquals(1, acc.size(), 'Person Account should be created');
        System.assertEquals('Subscriber', acc[0].FirstName);
        System.assertEquals('Guest', acc[0].LastName);
        System.assertEquals('test_no_contact@example.com', acc[0].PersonEmail);
        System.assertEquals('CBS Website', acc[0].LastConsentSource__c);

        List<Contact> con = [
            SELECT Id,HasOptedOutOfEmail 
            FROM Contact
            WHERE AccountId =: acc[0].Id
        ];

        System.assertEquals(1, con.size(), 'Contact should be created');
        System.assertEquals(false, con[0].HasOptedOutOfEmail);
    } 

    @isTest 
    static void testNewsletterSubscriptionAPI_UpdateSuccess_withContactAndAccount() {
        Account acc = new Account(Name='Test Account',LastConsentSource__c ='');
        insert acc;

        List<Contact> contactList = new List<Contact>();
        contactList.add(new Contact(AccountId = acc.Id, LastName = 'Contact 1',HasOptedOutOfEmail=true,Email = 'test@example.com'));
        contactList.add(new Contact(AccountId = acc.Id, LastName = 'Contact 2',HasOptedOutOfEmail=true,Email = 'test@example.com'));
        insert contactList;

        List<Id> contactIds = new List<Id>();
        for(Contact c: contactList) {
            contactIds.add(c.Id);
        }

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'email' => 'test@example.com'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        NewsletterSubscriptionAPI.NewsletterSubscription();
        Test.stopTest();

        System.assertEquals(200, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        System.assertEquals('success', res.get('status'));
        System.assertEquals('success', res.get('success_code'));

        List<Contact> updatedContacts = [
            SELECT Id, HasOptedOutOfEmail
            FROM Contact
            WHERE Id IN :contactIds
        ];

        for(Contact c: updatedContacts) {
            System.assertEquals(false, c.HasOptedOutOfEmail);
        }

        List<Account> updatedAccounts = [
            SELECT LastConsentSource__c
            FROM Account 
            WHERE Id =: acc.Id
        ];

        for(Account a: updatedAccounts) {
            System.assertEquals('CBS Website', a.LastConsentSource__c);
        }
    }

    @isTest 
    static void testNewsletterSubscriptionAPI_NoContactWithPersonAccount() {
        Id personRtId = [SELECT Id FROM RecordType WHERE SObjectType='Account' AND IsPersonType=true LIMIT 1].Id;
        Account existPA = new Account(
            RecordTypeId = personRtId,
            FirstName = 'Test',
            LastName = 'Acc',
            PersonEmail = 'exist_pa@example.com',
            PersonHasOptedOutOfEmail = true,
            LastConsentSource__c = ''
        );
        insert existPA;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'email' => 'exist_pa@example.com'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        NewsletterSubscriptionAPI.NewsletterSubscription();
        Test.stopTest();

        
        Account updatedPA = [SELECT LastName,PersonHasOptedOutOfEmail,LastConsentSource__c FROM Account WHERE Id=:existPA.Id];
        System.assertEquals('Acc', updatedPA.LastName);
        System.assertEquals(false, updatedPA.PersonHasOptedOutOfEmail);
        System.assertEquals('CBS Website', updatedPA.LastConsentSource__c);
    }


}
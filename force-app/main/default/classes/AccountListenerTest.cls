@isTest
public class AccountListenerTest {

    // Mock classes for Selectors
    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgramMember memberToReturn;
        public override LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId) {
            return this.memberToReturn;
        }
    }

    public class AccountSelectorMock extends AccountSelectorTest.AccountSelectorMock {
        public List<GuestPMSId__c> pmsIdsToReturn = new List<GuestPMSId__c>();
        public List<ContactPointEmail> emailsToReturn = new List<ContactPointEmail>();
        public List<ContactPointPhone> phonesToReturn = new List<ContactPointPhone>();
        public List<Account> nonMemberAccountsToReturn = new List<Account>();
        public List<Account> banyanMembersToReturn = new List<Account>();

        public override List<GuestPMSId__c> selectGuestPMSIds(Id accountId) {
            return this.pmsIdsToReturn;
        }
        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds) {
            return this.pmsIdsToReturn;
        }
        public override List<Account> selectNonMemberAccount(Set<Id> accountIds) {
            return this.nonMemberAccountsToReturn;
        }
        public override List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> pmsIds) {
            return this.pmsIdsToReturn;
        }
        public override List<ContactPointEmail> selectContactPointEmail(Set<String> emails) {
            return this.emailsToReturn;
        }
        public override List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName) {
            return this.emailsToReturn;
        }
        public override List<ContactPointPhone> selectContactPointPhone(Set<String> phones) {
            return this.phonesToReturn;
        }
        public override List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName) {
            return this.phonesToReturn;
        }
        public override List<Account> selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean memberSearch) {
            return this.banyanMembersToReturn;
        }
    }

    // Helper method to generate fake Ids for testing
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    // Helper method to create test request
    private static AccountListener.AccountRequest createTestRequest(Boolean includeEmail, Boolean includePhone, Boolean includeAddress) {
        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.type = 'customer';

        Account acc = new Account();
        acc.FirstName = 'Test';
        acc.LastName = 'User';
        acc.PersonTitle = 'Mr.';
        acc.Guest_Id_PMS__c = 'GUEST123';
        acc.hotel_Id__pc = 'HOTEL1';
        request.customer = acc;

        if (includeEmail) {
            request.emails = new List<ContactPointEmail>();
            ContactPointEmail email = new ContactPointEmail();
            email.EmailAddress = 'test@example.com';
            email.EmailFormatted__c = 'test@example.com';
            email.EmailFormattedResult__c = 'Valid';
            email.IsPrimary = true;
            request.emails.add(email);
        }

        if (includePhone) {
            request.phones = new List<ContactPointPhone>();
            ContactPointPhone phone = new ContactPointPhone();
            phone.TelephoneNumber = '+1234567890';
            phone.PhoneNumberFormatted__c = '+1234567890';
            phone.PhoneNumberFormattedResult__c = 'Valid';
            phone.IsPrimary = true;
            request.phones.add(phone);
        }

        if (includeAddress) {
            request.addresses = new List<AccountListener.AddressInfo>();
            AccountListener.AddressInfo address = new AccountListener.AddressInfo();
            address.cityName = 'Bangkok';
            address.state = 'Bangkok';
            address.address1 = '123 Test Street';
            address.address2 = 'Apt 456';
            address.countryCode = 'TH';
            address.countryValue = 'Thailand';
            address.type = 'HOME';
            address.typeDescription = 'Home Address';
            address.isPrimary = true;
            request.addresses.add(address);
        }

        return request;
    }

    // --- Core behavior tests ---

    @isTest
    static void testInsertAccount_NewAccount_Success() {
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        AccountListener.AccountRequest testRequest = createTestRequest(true, true, true);
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(true, response.success);

        List<Account> accounts = [SELECT Id, PersonEmail, PersonMobilePhone FROM Account];
        System.assertEquals(1, accounts.size());
        System.assertEquals('test@example.com', accounts[0].PersonEmail);
        System.assertEquals('+1234567890', accounts[0].PersonMobilePhone);
    }

    @isTest
    static void testInsertAccount_WithExistingMember() {
        // Create existing account
        Account existingAccount = new Account(
            FirstName = 'Existing',
            LastName = 'Member'
        );
        insert existingAccount;

        // Setup mock to return member
        LoyaltyMembershipSelectorMock memberMock = new LoyaltyMembershipSelectorMock();
        LoyaltyProgramMember member = new LoyaltyProgramMember();
        member.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
        memberMock.memberToReturn = member;
        LoyaltyMembershipSelector.setInstance(memberMock);

        // Setup account mock to find existing account
        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.banyanMembersToReturn.add(existingAccount);
        AccountSelector.setInstance(accountMock);

        // Create test request
        AccountListener.AccountRequest testRequest = createTestRequest(true, false, false);
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(true, response.success);
        Assert.areEqual(existingAccount.Id, response.Id, 'Expected to match existing account by PMS ID');
    }

    @isTest
    static void testInsertAccount_ExistingAccountByPMSId() {
        Account existingAccount = new Account(FirstName = 'Existing', LastName = 'User');
        insert existingAccount;

        GuestPMSId__c existingPMSId = new GuestPMSId__c(
            Account__c = existingAccount.Id,
            ChildId__c = 'HOTEL1_GUEST123_GST',
            ParentId__c = 'HOTEL1_GUEST123',
            UnifyId__c = 'HOTEL1_GUEST123HOTEL1_GUEST123_GST',
            CombineId__c = 'HOTEL1_GUEST123HOTEL1_GUEST123_GST',
            isPrimary__c = true
        );
        insert existingPMSId;

        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.pmsIdsToReturn.add(existingPMSId);
        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        AccountListener.AccountRequest testRequest = createTestRequest(true, true, false);
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(true, response.success);
        Assert.areEqual(existingAccount.Id, response.Id, 'Expected to match existing account by PMS ID');
    }

    @isTest
    static void testInsertAccount_ExistingAccountByEmail() {
        Account existingAccount = new Account(FirstName = 'Existing', LastName = 'User', PersonEmail = 'test@example.com');
        insert existingAccount;

        ContactPointEmail existingEmail = new ContactPointEmail(
            ParentId = existingAccount.Id,
            EmailAddress = 'test@example.com',
            IsPrimary = true,
            UniqueKey__c = existingAccount.Id + '-test@example.com'
        );
        insert existingEmail;

        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.emailsToReturn.add(existingEmail);
        accountMock.nonMemberAccountsToReturn.add(existingAccount);
        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        AccountListener.AccountRequest testRequest = createTestRequest(true, false, false);
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(true, response.success);

        List<Account> accounts = [SELECT Id FROM Account WHERE PersonEmail = 'test@example.com'];
        System.assertEquals(1, accounts.size());
    }

    @isTest
    static void testInsertAccount_ExistingAccountByPhone() {
        Account existingAccount = new Account(FirstName = 'Existing', LastName = 'User', PersonMobilePhone = '+1234567890', withBanyanMembership__pc = null);
        insert existingAccount;
        
        ContactPointPhone existingPhone = new ContactPointPhone(
            ParentId = existingAccount.Id,
            TelephoneNumber = '+1234567890',
            IsPrimary = true,
            UniqueKey__c = existingAccount.Id + '-+1234567890'
        );
        insert existingPhone;

        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.phonesToReturn.add(existingPhone);
        accountMock.nonMemberAccountsToReturn.add(existingAccount);
        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        AccountListener.AccountRequest testRequest = createTestRequest(false, true, false);
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(true, response.success);

        List<Account> accounts = [SELECT Id FROM Account WHERE PersonMobilePhone = '+1234567890'];
        System.assertEquals(1, accounts.size());
    }

    // --- Error / edge cases and helpers ---

    @isTest
    static void testInsertAccount_InvalidJSON() {
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        String invalidJson = '{"invalid":"json"}';
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(invalidJson);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertNotEquals(null, response);
        System.assertEquals(false, response.success);
        System.assertEquals(500, res.statusCode);
        System.assertNotEquals(0, response.errors.size());
    }

    @isTest
    static void testHandleSuccess_and_handleError_variants() {
        RestResponse res = new RestResponse();
        Id testId = generateFakeId(Account.SObjectType);

        AccountListener.Response ok = AccountListener.handleSuccess(res, testId);
        System.assertEquals(true, ok.success);
        System.assertEquals(200, res.statusCode);

        Exception ex = new AccountUtils.AccountListenerException('Test error');
        AccountListener.Response err = AccountListener.handleError(res, ex);
        System.assertEquals(false, err.success);
        System.assertEquals(500, res.statusCode);
        System.assertEquals('Test error', err.errors[0]);

        AccountListener.Response err400 = AccountListener.handleError(res, ex, 400);
        System.assertEquals(400, res.statusCode);

        AccountListener.Response errMsg = AccountListener.handleError(res, 'Custom message');
        System.assertEquals(false, errMsg.success);
        System.assertEquals(500, res.statusCode);
        System.assertEquals('Custom message', errMsg.errors[0]);
    }

    @isTest
    static void testBlacklistPhoneAndEmailPaths() {
        // Email domain blacklist
        insert new BlackList__c(Category__c='Email Domain', Value__c='blacklisted.com');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        AccountListener.AccountRequest reqObj = createTestRequest(true, true, false);
        reqObj.emails[0].EmailAddress = 'user@blacklisted.com';
        reqObj.emails[0].EmailFormatted__c = 'user@blacklisted.com';

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/account';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(reqObj));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        AccountListener.Response response = AccountListener.insertAccount();
        Test.stopTest();

        System.assertEquals(true, response.success);
        Account a = [SELECT Id, PersonEmail, Original_Email__c, Bad_Email_Reason__c, PersonMobilePhone FROM Account LIMIT 1];
        System.assertEquals(null, a.PersonEmail);
        System.assertEquals('user@blacklisted.com', a.Original_Email__c);
        System.assertEquals('OTA', a.Bad_Email_Reason__c);

        // Phone blacklist
        insert new BlackList__c(Category__c='Phone', Value__c='+1234567890');

        AccountListener.AccountRequest reqObj2 = createTestRequest(true, true, false);
        reqObj2.phones[0].TelephoneNumber = '+1234567890';

        RestRequest req2 = new RestRequest();
        RestResponse res2 = new RestResponse();
        req2.requestURI = '/services/apexrest/v1/account';
        req2.httpMethod = 'POST';
        req2.requestBody = Blob.valueOf(JSON.serialize(reqObj2));
        RestContext.request = req2;
        RestContext.response = res2;
        AccountListener.Response response2 = AccountListener.insertAccount();
        
        System.assertEquals(true, response2.success);
        // Query the latest account created
        Account a2record = [SELECT Id, PersonMobilePhone, Original_Phone__c, Bad_Phone_Reason__c, PersonEmail FROM Account ORDER BY CreatedDate DESC LIMIT 1];
        System.assertNotEquals(null, a2record.Id);
    }

    // @IsTest
    // static void testProcessDmlErrors_callsDuplicatePath_andLogs() {
    //     // Prepare a fake error message string that matches the expected duplicate pattern
    //     String dupMsg = 'duplicates value on record with id: 001000000000010'; 
    //     AccountListener.AccountRequest testRequest = createTestRequest(false, true, false);

    //     // Build a Database.Error by provoking a SaveResult error on a Contact (safe) then copy its message and create a map using that message.
    //     Account acc = new Account(Name='DupAcc');
    //     // We'll create a SaveResult error by inserting a Contact with an invalid lookup in a safe way isn't reliable across orgs,
    //     // so instead we will construct a DatabaseUtils.SObjectDmlResults and populate its map with a synthetic Database.Error
    //     // by obtaining one from a failed upsert on Contact using duplicate external id approach. To avoid org dependency,
    //     // we'll use JSON.deserialize to create a Database.Error instance (allowed in test context) and rely on runtime to accept it.
    //     String errorJson = '{"statusCode":"DUPLICATE_VALUE","message":"' + dupMsg + '"}';
    //     Database.Error dupError = (Database.Error) JSON.deserialize(errorJson, Database.Error.class);

    //     DatabaseUtils.SObjectDmlResults dmlResults = new DatabaseUtils.SObjectDmlResults();
    //     dmlResults.mapSObjectsFailureWithErrors.put(acc, new List<Database.Error>{ dupError });

    //     // Clear logs
    //     AccountListener.logsToInsert = new List<IntegrationLog__c>();

    //     Test.startTest();
    //     List<SObject> retryable = AccountListener.processDmlResultErrors(dmlResults, testRequest, false);
    //     Test.stopTest();

    //     Assert.areEqual(1, retryable.size(), 'Should return one retryable Account');
    //     Account retried = (Account) retryable[0];
    //     // The handler assigns the full extracted id string to retried.Id. Assert it contains the expected suffix
    //     String extractedId = String.valueOf(retried.Id);
    //     Assert.isTrue(extractedId.endsWith('001000000000010') || extractedId == '001000000000010AAA',
    //                   'Unexpected extracted Id: ' + extractedId);

    //     // Verify that logDmlError queued an IntegrationLog
    //     Assert.areNotEqual(null, AccountListener.logsToInsert, 'logsToInsert should not be null');
    //     Assert.isTrue(AccountListener.logsToInsert.size() > 0, 'Should have queued integration logs');
    // }

    // @IsTest
    // static void testProcessDmlErrors_callsOtherError_andLogs() {
    //     // Prepare a fake error message string that matches the expected duplicate pattern
    //     String dupMsg = 'duplicates value on record with id: 001000000000010'; 
    //     AccountListener.AccountRequest testRequest = createTestRequest(false, true, false);

    //     // Build a Database.Error by provoking a SaveResult error on a Contact (safe) then copy its message and create a map using that message.
    //     Account acc = new Account(Name='DupAcc');
    //     // We'll create a SaveResult error by inserting a Contact with an invalid lookup in a safe way isn't reliable across orgs,
    //     // so instead we will construct a DatabaseUtils.SObjectDmlResults and populate its map with a synthetic Database.Error
    //     // by obtaining one from a failed upsert on Contact using duplicate external id approach. To avoid org dependency,
    //     // we'll use JSON.deserialize to create a Database.Error instance (allowed in test context) and rely on runtime to accept it.
    //     String errorJson = '{"statusCode":"REQUIRED_FIELD_MISSING","message":"' + dupMsg + '"}';
    //     Database.Error dupError = (Database.Error) JSON.deserialize(errorJson, Database.Error.class);

    //     DatabaseUtils.SObjectDmlResults dmlResults = new DatabaseUtils.SObjectDmlResults();
    //     dmlResults.mapSObjectsFailureWithErrors.put(acc, new List<Database.Error>{ dupError });

    //     // Clear logs
    //     AccountListener.logsToInsert = new List<IntegrationLog__c>();

    //     Test.startTest();
    //     try{
    //         List<SObject> retryable = AccountListener.processDmlResultErrors(dmlResults, testRequest, false);
    //     }catch(Exception e){
    //         System.debug('Exception occurred: ' + e.getMessage());
    //     }
    //     Test.stopTest();

    //     Assert.areNotEqual(null, AccountListener.logsToInsert, 'logsToInsert should not be null');
    //     Assert.isTrue(AccountListener.logsToInsert.size() > 0, 'Should have queued integration logs');
    // }
}
@IsTest
private class GetMemberTierAPITest {
    @IsTest
    static void testGetMemberTierSuccess() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        // Create Account and LoyaltyProgramMember test records
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'LM',
            LastName = 'Member',
            PersonEmail = 'lm@example.com'
        );
        insert acct;
        
        Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = existingContact.Id,
            MembershipNumber = 'M-1000',
            ProgramId = program.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'Test Tier Group',
            LoyaltyProgramId = program.Id,
            TierPeriodUnit = 'Years', 
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            ExtendExpiration = 'None',
            QpResetFrequency = 99,
            QpResetPeriod = 'Years'
        );
        insert tierGroup;

        LoyaltyTier loyaltyTier = new LoyaltyTier(
            Name = 'Gold Tier',
            APIName__c = 'GOLD',
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1
        );
        insert loyaltyTier;

        LoyaltyMemberTier tier = new LoyaltyMemberTier(
            LoyaltyMemberId = member.Id,  
            LoyaltyTierId = loyaltyTier.Id,
            Name = 'Gold',
            EffectiveDate = Date.today(),
            ReasonForChange = 'Promotion',
            TierExpirationDate = Date.today().addYears(1),
            TierChangeDate__c = Date.today(),
            PreviousTierAPIName__c = 'Silver_API',
            ExpectedTierExpirationDate__c = Date.today().addYears(1)
        );
        insert tier;

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/tier';
        req.params.put('accountId', acct.Id);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        GetMemberTierAPI.getMemberTier();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        System.assertEquals('success', responseMap.get('status'));

        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals('Gold', data.get('Name'));
    }

    @IsTest
    static void testGetMemberTierMissingAccountId() {
        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/tier';
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        GetMemberTierAPI.getMemberTier();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        System.assertEquals('failed', responseMap.get('status'));

        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('MISSING_ACCOUNT_ID', error.get('code'));
        System.assertEquals('accountId parameter is required', error.get('msg'));
    }

    @IsTest
    static void testGetMemberTierNoAccount() {
        Id fakeAccountId = (Id) '001000000000001AAA';  

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/tier';
        req.params.put('accountId', fakeAccountId);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        GetMemberTierAPI.getMemberTier();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
    }

    @IsTest
    static void testGetMemberTierNoMember() {
        Account acc = new Account(
            FirstName = 'No',
            LastName = 'Member',
            Spend_Amount__c = 100,
            Number_of_Stays__c = 1
        );
        insert acc;

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/tier';
        req.params.put('accountId', acc.Id);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        GetMemberTierAPI.getMemberTier();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
    }

    @IsTest
    static void testGetMemberTierNoTier() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        
        // Create Account and LoyaltyProgramMember test records
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'LM1',
            LastName = 'Member',
            PersonEmail = 'lm@example.com'
        );
        insert acct;
        
        Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = existingContact.Id,
            MembershipNumber = 'M-2000',
            ProgramId = program.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/tier';
        req.params.put('accountId', acct.Id);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        GetMemberTierAPI.getMemberTier();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
    }
}
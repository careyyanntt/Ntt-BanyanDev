/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-07-09:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class LoyaltyTierListAPITest {


    @isTest 
    static void testLoyaltyTierListAPI_MissingAllParams() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_PARAMETER', err.get('code'));
    }

    @isTest 
    static void testLoyaltyTierListAPI_MissingProgramName() {
        String body = JSON.serialize(new Map<String, Object>());
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId', '001BS00001dWCBzYAO');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_PARAMETER', err.get('code'));

    }

    @isTest
    static void testLoyaltyTierListAPI_MissingAccountId() {
        String body = JSON.serialize(new Map<String, Object>());
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('Name' ,'withBanyan');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_PARAMETER', err.get('code'));

    }

    @isTest 
    static void testLoyaltyTierListAPI_ContactNotFound() {
        Account emptyContactAcc = new Account(Name = 'No Contact Account');
        insert emptyContactAcc;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',emptyContactAcc.Id);
        req.params.put('Name','withBanyan');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('CONTACT_NOT_FOUND', err.get('code'));
    }

    @isTest 
    static void testLoyaltyTierListAPI_MemberNotFound() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(AccountId = acc.Id, LastName = 'Test Contact');
        insert con;

        LoyaltyProgram program = new LoyaltyProgram(Name = 'TestProgram',Status = 'Active');
        insert program;   

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',acc.Id);
        req.params.put('Name','TestProgram');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MEMBER_NOT_FOUND', err.get('code'));
    }

    @isTest 
    static void testLoyaltyTierListAPI_TierNotFound() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(AccountId = acc.Id, LastName = 'Test Contact');
        insert con;

        LoyaltyProgram emptyTierProg = new LoyaltyProgram(Name = 'EmptyTierProgram',status = 'ACTIVE');
        insert emptyTierProg;

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'TestGroup',
            LoyaltyProgramId = emptyTierProg.Id,
            QpResetPeriod = 'Years',
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            QpResetFrequency = 1,
            ExtendExpiration = ''
            );
        insert tierGroup;

        LoyaltyProgramMember memberEmptyTier = new LoyaltyProgramMember(
            ContactId = con.Id,
            ProgramId = emptyTierProg.Id,
            MemberType = 'Individual',
            MembershipNumber = 'WB260021507',
            MemberStatus = 'Pending Activation',
            EnrollmentDate = Date.valueOf('2026-01-01')
        );
        insert memberEmptyTier;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',acc.Id);
        req.params.put('Name','EmptyTierProgram');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('TIER_NOT_FOUND', err.get('code'));

    }

    @isTest 
    static void testLoyaltyTierListAPI_FastTrackFalse() {

        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(AccountId = acc.Id, LastName = 'Test Contact');
        insert con;

        LoyaltyProgram program = new LoyaltyProgram(Name = 'TestProgram',Status = 'Active');
        insert program;   

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'TestGroup',
            LoyaltyProgramId = program.Id,
            QpResetPeriod = 'Years',
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            QpResetFrequency = 1,
            ExtendExpiration = ''
            );
        insert tierGroup;

        LoyaltyTier tier1 = new LoyaltyTier(
            Name = 'Tier1',
            APIName__c = 'Tier1_API',
            Color = '#FFFFFF',
            MinimumSpend__c = 0.0,
            MinimumStay__c = 0.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1,
            FastTrackThreshold__c = null
        );
        LoyaltyTier tier2 = new LoyaltyTier(
            Name = 'Tier2',
            APIName__c = 'Tier2_API',
            Color = '#000000',
            MinimumSpend__c = 1000.0,
            MinimumStay__c = 4.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 2,
            FastTrackThreshold__c = 2
        );
        insert new List<LoyaltyTier>{tier1, tier2};

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = con.Id,
            ProgramId = program.Id,
            MemberType = 'Individual',
            MembershipNumber = 'WB260021507',
            MemberStatus = 'Pending Activation',
            EnrollmentDate = Date.valueOf('2026-01-01'),
            FastTrackExpiryDate__c = Date.valueOf('2027-01-01'),
            FastTrackEligible__c = false
        );
        insert member;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',acc.Id);
        req.params.put('Name','TestProgram');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String respBody = RestContext.response.responseBody.toString();
        Map<String, Object> respMap = (Map<String, Object>)JSON.deserializeUntyped(respBody);
        System.assertEquals(true, respMap.get('done'));
        System.assertEquals(2, respMap.get('totalSize'));
        List<Object> records = (List<Object>)respMap.get('records');
        System.assertEquals(2, records.size());
        Map<String, Object> rec1 = (Map<String, Object>)records[0];
        System.assertEquals(0.0, rec1.get('MinimumStay__c'));
        Map<String, Object> rec2 = (Map<String, Object>)records[1];
        System.assertEquals(4.0, rec2.get('MinimumStay__c'));
    }

    @isTest 
    static void testLoyaltyTierListAPI_FastTrackExpired() {

        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(AccountId = acc.Id, LastName = 'Test Contact');
        insert con;

        LoyaltyProgram program = new LoyaltyProgram(Name = 'TestProgram',Status = 'Active');
        insert program;   

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'TestGroup',
            LoyaltyProgramId = program.Id,
            QpResetPeriod = 'Years',
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            QpResetFrequency = 1,
            ExtendExpiration = ''
            );
        insert tierGroup;

        LoyaltyTier tier1 = new LoyaltyTier(
            Name = 'Tier1',
            APIName__c = 'Tier1_API',
            Color = '#FFFFFF',
            MinimumSpend__c = 0.0,
            MinimumStay__c = 0.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1,
            FastTrackThreshold__c = null
        );
        LoyaltyTier tier2 = new LoyaltyTier(
            Name = 'Tier2',
            APIName__c = 'Tier2_API',
            Color = '#000000',
            MinimumSpend__c = 1000.0,
            MinimumStay__c = 4.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 2,
            FastTrackThreshold__c = 2
        );
        insert new List<LoyaltyTier>{tier1, tier2};

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = con.Id,
            ProgramId = program.Id,
            MemberType = 'Individual',
            MembershipNumber = 'WB260021507',
            MemberStatus = 'Pending Activation',
            EnrollmentDate = Date.valueOf('2026-01-01'),
            FastTrackExpiryDate__c = Date.valueOf('2026-03-01'),
            FastTrackEligible__c = true
        );
        insert member;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',acc.Id);
        req.params.put('Name','TestProgram');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String respBody = RestContext.response.responseBody.toString();
        Map<String, Object> respMap = (Map<String, Object>)JSON.deserializeUntyped(respBody);
        System.assertEquals(true, respMap.get('done'));
        System.assertEquals(2, respMap.get('totalSize'));
        List<Object> records = (List<Object>)respMap.get('records');
        System.assertEquals(2, records.size());
        Map<String, Object> rec1 = (Map<String, Object>)records[0];
        System.assertEquals(0.0, rec1.get('MinimumStay__c'));
        Map<String, Object> rec2 = (Map<String, Object>)records[1];
        System.assertEquals(4.0, rec2.get('MinimumStay__c'));
    }

    @isTest 
    static void testLoyaltyTierListAPI_FastTrackTrueAndNotExpire() {

        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(AccountId = acc.Id, LastName = 'Test Contact');
        insert con;

        LoyaltyProgram program = new LoyaltyProgram(Name = 'TestProgram',Status = 'Active');
        insert program;   

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'TestGroup',
            LoyaltyProgramId = program.Id,
            QpResetPeriod = 'Years',
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            QpResetFrequency = 1,
            ExtendExpiration = ''
            );
        insert tierGroup;

        LoyaltyTier tier1 = new LoyaltyTier(
            Name = 'Tier1',
            APIName__c = 'Tier1_API',
            Color = '#FFFFFF',
            MinimumSpend__c = 0.0,
            MinimumStay__c = 0.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1,
            FastTrackThreshold__c = null
        );
        LoyaltyTier tier2 = new LoyaltyTier(
            Name = 'Tier2',
            APIName__c = 'Tier2_API',
            Color = '#000000',
            MinimumSpend__c = 1000.0,
            MinimumStay__c = 4.0,
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 2,
            FastTrackThreshold__c = 2
        );
        insert new List<LoyaltyTier>{tier1, tier2};

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = con.Id,
            ProgramId = program.Id,
            MemberType = 'Individual',
            MembershipNumber = 'WB260021507',
            MemberStatus = 'Pending Activation',
            EnrollmentDate = Date.valueOf('2026-01-01'),
            FastTrackExpiryDate__c = Date.valueOf('2027-03-01'),
            FastTrackEligible__c = true
        );
        insert member;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.params.put('accountId',acc.Id);
        req.params.put('Name','TestProgram');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        LoyaltyTierListAPI.getLoyaltyTierList();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String respBody = RestContext.response.responseBody.toString();
        Map<String, Object> respMap = (Map<String, Object>)JSON.deserializeUntyped(respBody);
        System.assertEquals(true, respMap.get('done'));
        System.assertEquals(2, respMap.get('totalSize'));
        List<Object> records = (List<Object>)respMap.get('records');
        System.assertEquals(2, records.size());
        Map<String, Object> rec1 = (Map<String, Object>)records[0];
        System.assertEquals(0.0, rec1.get('MinimumStay__c'));
        Map<String, Object> rec2 = (Map<String, Object>)records[1];
        System.assertEquals(2, rec2.get('MinimumStay__c'));

    }
}
@IsTest
private class GetVoucherListAPITest {

    @TestSetup
    static void setup() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Account acct = new Account(Name = 'Test Account');
        insert acct;

        Contact con = new Contact(LastName = 'Member', AccountId = acct.Id);
        insert con;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = con.Id,
            MembershipNumber = 'M-1000',
            ProgramId = program.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;

        Property__c testProperty = new Property__c(
            Name = 'Banyan Test Hotel',
            Hotel_Id__c = 'HOTEL-001',
            PMSHotelId__c = 'HOTEL-001'
        );
        insert testProperty;

        List<VoucherDefinition> defs = new List<VoucherDefinition>();
        for (Integer i = 0; i < 3; i++) {
            VoucherDefinition def = new VoucherDefinition(
                Name = 'Def ' + i,
                Category__c = (i < 2) ? 'Instant Perk' : 'Member Benefit',
                EffectiveDate = Date.today(),
                ExpirationDate = Date.today().addDays(30 + i),
                ImageUrl = 'http://example.com/img' + i,
                Terms_and_Conditions__c = 'Terms ' + i,
                UsageCondition__c = 'Usage ' + i,
                Description = 'Desc ' + i,
                ExpirationType = 'FixedDate',
                Type = 'FixedValue',
                FaceValue = 1
            );
            defs.add(def);
        }
        insert defs;

        List<Voucher> vouchers = new List<Voucher>();
        for (Integer i = 0; i < 10; i++) {
            Voucher v = new Voucher(
                Status = (i < 5) ? 'Issued' : 'Redeemed',   
                VoucherDefinitionId = defs[i / 4].Id,       // 0,1,2,3->def0; 4,5,6,7->def1; 8,9->def2
                LoyaltyProgramMemberId = member.Id,
                ContactId = con.Id,
                AccountId = acct.Id,
                VoucherCode = 'CODE' + i,
                EffectiveDate = Date.today().addDays(i),
                ExpirationDate = Date.today().addDays(30 + i),
                RedeemedDate__c = (i >=5) ? Date.today() : null,
                RedeemedProperty__c = (i >=5) ? testProperty.Id : null
            );
            vouchers.add(v);
        }
        insert vouchers;

        System.debug('Inserted ' + vouchers.size() + ' vouchers.');
    }

    private static void setRestContext(Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/vouchers';
        req.httpMethod = 'GET';
        if (params != null) {
            for (String key : params.keySet()) {
                req.params.put(key, params.get(key));
            }
        }
        RestContext.request = req;
        RestContext.response = new RestResponse();
    }

    @IsTest
    static void testGetVoucherListSuccess() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        List<Voucher> existing = [SELECT Id FROM Voucher WHERE Contact.AccountId = :acc.Id];
        System.assert(existing.size() > 0, 'No vouchers found for account');

        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'ExpirationDate',
            'sortOrder' => 'desc',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', responseMap.get('status'));
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(10, data.get('totalSize'), 'Total size should be 10');
        System.assertEquals(10, data.get('limit'));
        System.assertEquals(0, data.get('offset'));
        System.assertEquals(1, data.get('totalPages'));
        System.assertEquals(true, data.get('done'));

        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assert(logs.size() > 0, 'Integration log should be created');
    }

    @IsTest
    static void testGetVoucherListNoRecords() {
        Id fakeAccountId = (Id) '001000000000001AAA';
        Map<String, String> params = new Map<String, String>{
            'accountId' => fakeAccountId,
            'status' => 'Issued',
            'category' => 'Instant Perk',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(0, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListMissingParameters() {
        Map<String, String> params = new Map<String, String>{
            'status' => 'Issued',
            //'category' => 'Instant Perk',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc'
            //'offset' => '0',
            //'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', responseMap.get('status'));
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('MISSING_PARAMETER', error.get('code'));
    }

    @IsTest
    static void testGetVoucherListInvalidSortOrder() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued',
            'category' => 'Instant Perk',
            'orderBy' => 'ExpirationDate',
            'sortOrder' => 'invalid',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', responseMap.get('status'));
    }

    @IsTest
    static void testGetVoucherListOrderByDefault() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued',
            'category' => 'Instant Perk',
            'orderBy' => 'NonExistent',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', responseMap.get('status'));
    }

    @IsTest
    static void testGetVoucherListPaginationBoundaries() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '-5',
            'limit' => '3000'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(0, data.get('offset'));   
        System.assertEquals(2000, data.get('limit')); 
    }

    @IsTest
    static void testGetVoucherListFilterBySingleStatus() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(5, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListFilterByMultipleStatus() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(10, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListFilterBySingleCategory() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(8, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListFilterByMultipleCategory() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(10, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListEmptyStatusSet() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => '', 
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', responseMap.get('status'));
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('MISSING_PARAMETER', error.get('code'));
    }

    @IsTest
    static void testGetVoucherListEmptyCategorySet() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => '',   
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '20'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(10, data.get('totalSize'));
    }

    @IsTest
    static void testGetVoucherListServerError() {
        Map<String, String> params = new Map<String, String>{
            'accountId' => 'invalidId',   
            'status' => 'Issued',
            'category' => 'Instant Perk',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'));
        System.assert(((String)error.get('msg')).contains('An internal error occurred'));
    }

    @IsTest
    static void testGetVoucherListResponseTruncation() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '0',
            'limit' => '10'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
    }

    @IsTest
    static void testGetVoucherListPaginationWithOffset() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc',
            'offset' => '3',
            'limit' => '4'
        };
        setRestContext(params);

        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(10, data.get('totalSize'));
        System.assertEquals(4, data.get('limit'));
        System.assertEquals(3, data.get('offset'));
        System.assertEquals(3, data.get('totalPages')); 
        System.assertEquals(false, data.get('done'));   
        List<Object> records = (List<Object>) data.get('records');
        System.assertEquals(4, records.size());
    }

    @isTest 
    static void testGetVoucherListNoPagination() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Map<String, String> params = new Map<String, String>{
            'accountId' => acc.Id,
            'status' => 'Issued,Redeemed',
            'category' => 'Instant Perk,Member Benefit',
            'orderBy' => 'EffectiveDate',
            'sortOrder' => 'asc'
            // NO offset, NO limit
        };
        setRestContext(params);
        Test.startTest();
        GetVoucherListAPI.GetVoucherList();
        Test.stopTest();
        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');

        System.assertEquals(10, data.get('totalSize'));
        System.assertEquals(null, data.get('offset'));
        System.assertEquals(null, data.get('limit'));
        System.assertEquals(null, data.get('totalPages'));
        System.assertEquals(true, data.get('done'));

        List<Object> records = (List<Object>) data.get('records');
        System.assertEquals(10, records.size());
    }
}
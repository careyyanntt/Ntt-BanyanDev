/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-16:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest
private class GetStayAndVoucherCountsAPITest {
    
    @isTest 
    static void GetStayAndVoucherCounts_MissingParameter() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_ACCOUNT_ID', error.get('code'), 'error code should be MISSING_ACCOUNT_ID');
    }

    @isTest 
    static void GetStayAndVoucherCounts_NoAccounIdFound() {
        
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        String invalidAccountId = '00AA000000000000A';
        req.params.put('accountId', invalidAccountId);

        Test.startTest();
        GetStayAndVoucherCountsAPI.getStayAndVoucherCounts();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'), 'SERVER_ERROR');
    }

    @isTest 
    static void GetStayAndVoucherCounts_Multiple_Resvs_And_Vuchers() {
        Property__c prop = new Property__c(Name = 'Test_Hotel001',Hotel_Id__c = 'BTTHBK', PMSHotelId__c = 'Test001');
        insert prop;

        Account acc = new Account(Name = 'Test Member Acct');
        insert acc;

        Contact con = new Contact(LastName = 'Con A',AccountId = acc.Id);
        insert con;

        Reservation__c resv1 = new Reservation__c (
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHBK001',
            Property__c = prop.Id,
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(3),
            Reservation_Status__c = 'Reserved'
        );

        Reservation__c resv2 = new Reservation__c (
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHBK002',
            Property__c = prop.Id,
            Arrival_Date__c = Date.today().addDays(4),
            Departure_Date__c = Date.today().addDays(6),
            Reservation_Status__c = 'Reserved'
        );

        insert new List<Reservation__c>{resv1, resv2};

        Voucher v1 = new Voucher(ContactId = con.Id, Status = 'Issued', EffectiveDate = Date.today());
        Voucher v2 = new Voucher(ContactId = con.Id, Status = 'Issued', EffectiveDate = Date.today());
        Voucher v3 = new Voucher(ContactId = con.Id, Status = 'Issued', EffectiveDate = Date.today());
        insert new List<Voucher>{v1, v2, v3};

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);
        
        Test.startTest();
        GetStayAndVoucherCountsAPI.getStayAndVoucherCounts();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals(200, res.statusCode);
        System.assertEquals('success', result.get('status'));
        System.assertEquals(2, data.get('upcomingResvCount'));
        System.assertEquals(3, data.get('activeVoucherCount'));
    }

    @isTest 
    static void GetStayAndVoucherCounts_No_Resvs_No_Vuchers() {

        Account acc = new Account(Name = 'Test Member Acct02');
        insert acc;

        Contact con = new Contact(LastName = 'Con B',AccountId = acc.Id);
        insert con;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);
        
        Test.startTest();
        GetStayAndVoucherCountsAPI.getStayAndVoucherCounts();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals(200, res.statusCode);
        System.assertEquals('success', result.get('status'));
        System.assertEquals(0, data.get('upcomingResvCount'));
        System.assertEquals(0, data.get('activeVoucherCount'));



    }

    @isTest 
    static void GetStayAndVoucherCounts_Has_Resvs_No_Vuchers() {

        Property__c prop = new Property__c(Name = 'Test_Hotel002',Hotel_Id__c = 'BTTHPK', PMSHotelId__c = 'Test002');
        insert prop;

        Account acc = new Account(Name = 'Test Member Acct');
        insert acc;

        Contact con = new Contact(LastName = 'Con A',AccountId = acc.Id);
        insert con;

        Reservation__c resv = new Reservation__c (
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHPK001',
            Property__c = prop.Id,
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(3),
            Reservation_Status__c = 'Reserved'
        );
        insert resv;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);
        
        Test.startTest();
        GetStayAndVoucherCountsAPI.getStayAndVoucherCounts();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals(200, res.statusCode);
        System.assertEquals('success', result.get('status'));
        System.assertEquals(1, data.get('upcomingResvCount'));
        System.assertEquals(0, data.get('activeVoucherCount'));
    }

    @isTest 
    static void GetStayAndVoucherCounts_Account_No_Contact() {
        Account acc = new Account(Name = 'Account Without Contact');
        insert acc;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stats';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);
        
        Test.startTest();
        GetStayAndVoucherCountsAPI.getStayAndVoucherCounts();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');
        System.assertEquals(0, data.get('activeVoucherCount'));


    }
}
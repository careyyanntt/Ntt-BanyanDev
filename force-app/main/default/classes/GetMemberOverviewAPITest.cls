/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-15:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest
private class GetMemberOverviewAPITest {

    private static final String PICKLIST_RESERVED = 'Reserved';
    private static final String PICKLIST_ISSUED = 'Issued';

    @isTest
    static void  testGetMemberOverview_MissingParameter() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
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
    static void testGetMemberOverview_NoAccounIdFound() {

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        String invalidAccountId = '00AA000000000000A';
        req.params.put('accountId', invalidAccountId);

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'), 'SERVER_ERROR');
    }

    @isTest 
    static void testGetMemberOverview_Has_Reservation_And_Issued_Voucher() {

        Property__c prop = new Property__c(
        SynxisPropertyCode__c = 'HOTEL001',
        Hotel_Id__c = 'BTSAAS',
        Name = 'Banyan Tree AlUla',
        PMSHotelId__c = 'HB850'
        );
        insert prop;

        Account acc = new Account(Name = 'Member Has Voucher');
        insert acc;

        Contact con = new Contact(LastName = 'Con A', AccountId = acc.Id);
        insert con;

        Reservation__c resv = new Reservation__c(
            Guest__c = acc.Id,
            Property__c = prop.Id,
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(3),
            BookingEngineConfirmNo__c = 'BTSAASTEST001',
            Computed_Reservation_Status__c = PICKLIST_RESERVED,
            combinedKey__c = 'BTSAAS69573399'
        );
        insert resv;

        Voucher vou = new Voucher(ContactId = con.Id,Status = PICKLIST_ISSUED, EffectiveDate = Date.today());
        insert vou;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals(200, res.statusCode);
        System.assertEquals('success', result.get('status'));
        System.assertNotEquals(null, data.get('reservation'));
        System.assertEquals(1, data.get('activeVoucherCount'));

        Map<String, Object> resData = (Map<String, Object>)data.get('reservation');
        System.assertEquals('HOTEL001', resData.get('hotelId'));
        System.assertEquals('BTSAAS', resData.get('hotelCode'));
        System.assertEquals('Banyan Tree AlUla', resData.get('hotelName'));
        System.assertEquals(Date.today().addDays(1), Date.valueOf((String)resData.get('checkInDate')));
        System.assertEquals(Date.today().addDays(3), Date.valueOf((String)resData.get('checkOutDate')));
        System.assertEquals('BTSAASTEST001', resData.get('confirmationNumber'));
        

    }

    @isTest 
    static void testGetMemberOverview_NoUpcomingResv_NoActiveVoucher() {
        Account acc = new Account(Name = 'Member No Reservation');
        insert acc;

        Contact con = new Contact(LastName = 'Con B', AccountId = acc.Id);
        insert con;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertEquals(null, data.get('reservation'));
        System.assertEquals(0, data.get('activeVoucherCount'));
    }

    @isTest 
    static void testGetMemberOverview_Has_Reservation_No_Voucher() { 
        Property__c prop = new Property__c(
            SynxisPropertyCode__c = 'HOTEL002',
            Hotel_Id__c = 'BTSAAS',
            Name = 'Banyan Tree AlUla',
            PMSHotelId__c = 'HB850'
        );
        insert prop;

        Account acc = new Account(Name = 'Member No Voucher');
        insert acc;

        Contact con = new Contact(LastName = 'Con C', AccountId = acc.Id);
        insert con;

        Reservation__c resv = new Reservation__c(
            Guest__c = acc.Id,
            Property__c = prop.Id,
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(3),
            BookingEngineConfirmNo__c = 'BTSAASTEST002',
            Computed_Reservation_Status__c = PICKLIST_RESERVED,
            combinedKey__c = 'BTSAAS69573398'
        );
        insert resv;


        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');

        System.assertNotEquals(null, data.get('reservation'));
        System.assertEquals(0, data.get('activeVoucherCount'));
    }

    @isTest 
    static void testGetMemberOverview_Account_No_Contact() {
         Account acc = new Account(Name = 'Account Without Contact');
        insert acc;

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('accountId', acc.Id);

        Test.startTest();
        GetMemberOverviewAPI.getMemberOverview();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>)result.get('data');
        System.assertEquals(0, data.get('activeVoucherCount'));

    }

   

    
}
/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-08-26:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class GetStayDetailAPITest {
    @TestSetup
    static void makeData(){
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Property__c prop = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'BTTHBK',
            SynxisPropertyCode__c = 'SYN001',
            PMSHotelId__c = 'Test001'
        );
        insert prop;

        ReservationMasterData__c sc = new ReservationMasterData__c(
            Name = 'SourceCode__BTW',
            ExternalKey__c = 'SourceCode__BTW',
            FieldName__c = 'SourceCode',
            FieldValue__c = 'BTW',
            Description_CN__c = '官网'
        );
        insert sc;
        
        Reservation__c res = new Reservation__c(
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHBK001',
            Property__c = prop.Id,
            SourceCode__c = sc.Id,
            Source_Code__c = 'BTW' , 
            Reservation_Status__c = 'Checked Out',
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(2),
            Cancellation_Date__c = null,
            Adult_Count__c = 2,
            Child_Count__c = 1,
            Rate_Amount__c = 100 ,
            Rate_Currency__c = 'CNY',
            Room_Type__c = 'STD',
            Room_Id__c = '102',
            BookingEngineConfirmNo__c = '64216SG088665',
            TotalUSD__c = 150 ,
            IsQualifiedStay__c = true
        );
        insert res;

        Reservation_Line_Item__c res_line_item = new Reservation_Line_Item__c(
            Name = 'Test ReservationLineItem',
            Reservation__c = res.Id,
            Combined_Key__c = 'Test001',
            Rate_Code__c = '001',
            Rate_Currency__c = 'KRW',
            Reservation_Line_Item_Date__c = Date.valueOf('2026-08-15'),
            Total_Rate_Before_Tax__c = 200
        );

        insert res_line_item;

    }


    @isTest
    static void testGetStayDetailAPI_MissingAccountId() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        Account acc = [SELECT Id FROM Account WHERE NAME = 'Test Account'];
        Reservation__c rsvId = [SELECT Id FROM Reservation__c WHERE Guest__c =: acc.Id];
        req.params.put('reservationId', rsvId.Id);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetStayDetailAPI.GetStayDetail();
        Test.stopTest();

        System.assertEquals(400, res.statusCode);
         Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_PARAMETER', error.get('code'));
    }

    @isTest 
    static void testGetStayDetailAPI_MissingReservationId() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        Account acc = [SELECT Id FROM Account WHERE NAME = 'Test Account'];
        req.params.put('accountId', acc.Id);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetStayDetailAPI.GetStayDetail();
        Test.stopTest();

        System.assertEquals(400, res.statusCode);
         Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_PARAMETER', error.get('code'));
    }

    @isTest 
    static void testGetStayDetailAPI_Success() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        Account acc = [SELECT Id FROM Account WHERE NAME = 'Test Account'];
        Reservation__c resv = [
                SELECT Id FROM Reservation__c
                WHERE Guest__c =: acc.Id
         ];

        req.params.put('accountId', acc.Id);
        req.params.put('reservationId',resv.Id);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetStayDetailAPI.GetStayDetail();
        Test.stopTest();

        System.assertEquals(200, res.statusCode);
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', response.get('status'));
        Map<String,Object> dataMap = (Map<String,Object>)response.get('data');

    }

    @isTest 
    static void testGetStayDetailAPI_DataNotFound() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();

        Account acc = [SELECT Id FROM Account WHERE NAME = 'Test Account'];
        String fakeResvId = '000000000000000AAA';

        req.params.put('accountId', acc.Id);
        req.params.put('reservationId',fakeResvId);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetStayDetailAPI.GetStayDetail();
        Test.stopTest();

        System.assertEquals(400, res.statusCode);
         Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'));
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('DATA_NOT_FOUND', error.get('code'));

    }
}
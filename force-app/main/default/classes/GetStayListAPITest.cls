/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-26:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class GetStayListAPITest {

    @TestSetup
    static void makeData(){

        Account acc = new Account(Name = 'Test Member Acct');
        insert acc;

        Property__c prop = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'BTTHBK',
            SynxisPropertyCode__c = 'SYN001',
            PMSHotelId__c = 'Test001'
        );
        insert prop;

        ReservationMasterData__c sc1 = new ReservationMasterData__c(
            Name = 'SourceCode__BTW',
            ExternalKey__c = 'SourceCode__BTW',
            FieldName__c = 'SourceCode',
            FieldValue__c = 'BTW',
            Description_CN__c = '官网'
        );
        insert sc1;

        ReservationMasterData__c sc2 = new ReservationMasterData__c(
            Name = 'SourceCode__SNW',
            ExternalKey__c = 'SourceCode__SNW',
            FieldName__c = 'SourceCode',
            FieldValue__c = 'SNW',
            Description_CN__c = '小程序'
        );
        insert sc2;

        
        Reservation__c res1 = new Reservation__c(
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHBK001',
            Property__c = prop.Id,
            SourceCode__c = sc1.Id,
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
        insert res1;


            Reservation__c res2 = new Reservation__c(
            Guest__c = acc.Id,
            combinedKey__c = 'BTTHBK002',
            Property__c = prop.Id,
            SourceCode__c = sc2.Id,
            Source_Code__c = 'SNW' , 
            Reservation_Status__c = 'Cancelled',
            Arrival_Date__c = Date.today().addDays(1),
            Departure_Date__c = Date.today().addDays(2),
            Cancellation_Date__c = null,
            Adult_Count__c = 2,
            Child_Count__c = 1,
            Rate_Amount__c = 100 ,
            Rate_Currency__c = 'CNY',
            Room_Type__c = 'STD',
            Room_Id__c = '102',
            BookingEngineConfirmNo__c = '64216SG088667',
            TotalUSD__c = 150 ,
            IsQualifiedStay__c = false
        );
        insert res2;
        
    }


    @isTest 
    static void GetStayListAPI_MissingParameter() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        req.params.put('reservationStatus','Checked Out');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Desc');
        req.params.put('offset','0');
        req.params.put('limit','10');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_PARAMETER', error.get('code'), 'error code should be MISSING_PARAMETER');
    }

    @isTest 
    static void GetStayListAPI_PaginationBoundary() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Acct'];
        req.params.put('accountId',acc.Id);
        req.params.put('reservationStatus','Checked Out');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Desc');
        req.params.put('offset','-10');
        req.params.put('limit','3000');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) response.get('data');
        System.assertEquals(0, data.get('offset'),'offset should be 0 when input is negative');
        System.assertEquals(2000, data.get('limit'),'limit should be capped at 2000');
    }

    @isTest 
    static void GetStayListAPI_MutiResvStatusAndDescSuccess() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Acct'];
        req.params.put('accountId',acc.Id);
        req.params.put('reservationStatus','Checked Out,Cancelled');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Desc');
        req.params.put('offset','0');
        req.params.put('limit','10');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) response.get('data');
        System.assertEquals(0, data.get('offset'),'offset should be 0');
        System.assertEquals(10, data.get('limit'),'limit should be 10');
        System.assertEquals(2, data.get('totalSize'),'totalSize should be 2');
        System.assertEquals(1, data.get('totalPages'),'totalPages should be 1');
        System.assertEquals(true, data.get('done'),'done should be true');

        List<Object> recordsRaw = (List<Object>)data.get('records');
        Map<String,Object> record_1 = (Map<String,Object>) recordsRaw[0];
        Map<String,Object> record_2 = (Map<String,Object>) recordsRaw[1];
        System.assertEquals('64216SG088667', record_1.get('BookingEngineConfirmNo__c'),'BookingEngineConfirmNo__c should be 64216SG088667');
        System.assertEquals('64216SG088665', record_2.get('BookingEngineConfirmNo__c'),'BookingEngineConfirmNo__c should be 64216SG088665');
    }

    @isTest 
    static void GetStayListAPI_SingleResvStatusAndAscSuccess() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Acct'];
        req.params.put('accountId',acc.Id);
        req.params.put('reservationStatus','Checked Out');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Asc');
        req.params.put('offset','0');
        req.params.put('limit','10');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) response.get('data');
        System.assertEquals(0, data.get('offset'),'offset should be 0');
        System.assertEquals(10, data.get('limit'),'limit should be 10');
        System.assertEquals(1, data.get('totalSize'),'totalSize should be 1');
        System.assertEquals(1, data.get('totalPages'),'totalPages should be 1');
        System.assertEquals(true, data.get('done'),'done should be true');

        List<Object> recordsRaw = (List<Object>)data.get('records');
        Map<String,Object> record = (Map<String,Object>) recordsRaw[0];
        System.assertEquals('64216SG088665', record.get('BookingEngineConfirmNo__c'),'BookingEngineConfirmNo__c should be 64216SG088665');

    }

    @isTest 
    static void GetStayListAPI_MultiRecordsPaginationSuccess() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Acct'];
        req.params.put('accountId',acc.Id);
        req.params.put('reservationStatus','Checked Out,Cancelled');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Desc');
        req.params.put('offset','0');
        req.params.put('limit','1');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) response.get('data');
        System.assertEquals(0, data.get('offset'),'offset should be 0');
        System.assertEquals(1, data.get('limit'),'limit should be 1');
        System.assertEquals(2, data.get('totalSize'),'totalSize should be 2');
        System.assertEquals(2, data.get('totalPages'),'totalPages should be 2');
        System.assertEquals(false, data.get('done'),'done should be false');

        List<Object> recordsRaw = (List<Object>)data.get('records');
        Map<String,Object> record = (Map<String,Object>) recordsRaw[0];
        System.assertEquals('64216SG088667', record.get('BookingEngineConfirmNo__c'),'BookingEngineConfirmNo__c should be 64216SG088667');
    }

    @isTest 
    static void GetStayListAPI_SynxisBookingFlag() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/stays';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Acct'];
        req.params.put('accountId',acc.Id);
        req.params.put('reservationStatus','Checked Out,Cancelled');
        req.params.put('orderBy','DepartureDate');
        req.params.put('sortOrder','Desc');
        req.params.put('offset','0');
        req.params.put('limit','10');


        Test.startTest();
        GetStayListAPI.GetStayList();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> data = (Map<String, Object>) response.get('data');

        List<Object> recordsRaw = (List<Object>)data.get('records');
        Map<String,Object> record_1 = (Map<String,Object>) recordsRaw[0];
        Map<String,Object> record_2 = (Map<String,Object>) recordsRaw[1];
        System.assertEquals('SNW', record_1.get('Source_Code__c'),'Source_Code__c should be SNW');
        System.assertEquals(false, record_1.get('is_synxis_booking'),'is_synxis_booking should be false');


        System.assertEquals(true, record_2.get('is_synxis_booking'),'is_synxis_booking should be true');
        System.assertEquals('BTW', record_2.get('Source_Code__c'),'Source_Code__c should be BTW');
    }
}
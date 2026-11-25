@IsTest
private class UpdateVoucherAPITest {

    @IsTest
    static void testUpdateVoucherSuccess_NonRedeemed() {
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id,
            'Status' => 'Cancelled'   
        };
        String jsonBody = JSON.serialize(requestBody);
        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);

        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        System.assertEquals('success', responseMap.get('status'));
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals(testVoucher.Id, data.get('Id'));

        Voucher updated = [SELECT Id, Status, RedeemedDate__c, RedeemedProperty__c, UseDate 
                              FROM Voucher WHERE Id = :testVoucher.Id];
        System.assertEquals('Cancelled', updated.Status);

        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assert(logs.size() > 0, '应创建集成日志');
    }

    @IsTest
    static void testUpdateVoucherSuccess_RedeemedWithProperty() {

        Property__c hotel = new Property__c(
            Name = 'Test Hotel',
            PMSHotelId__c = 'PMS123',
            PMSInstance__c = 'PMS123',
            Hotel_Id__c = 'H123'  
        );
        insert hotel;
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id,
            'PropertyCode' => hotel.Hotel_Id__c,
            'Status' => 'Redeemed'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);

        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals('Redeemed', data.get('Status'));

        Voucher updated = [SELECT Id, Status, RedeemedDate__c, RedeemedProperty__c, UseDate 
                              FROM Voucher WHERE Id = :testVoucher.Id];
        System.assertEquals('Redeemed', updated.Status);
    }

    @IsTest
    static void testUpdateVoucherMissingId() {
        Map<String, Object> requestBody = new Map<String, Object>{
            'Status' => 'Redeemed'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        System.assertEquals('failed', responseMap.get('status'));
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('MISSING_VOUCHER_ID', error.get('code'));
        System.assertEquals('Id parameter is required', error.get('msg'));
    }

    @IsTest
    static void testUpdateVoucherMissingStatus() {
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('MISSING_VOUCHER_STATUS', error.get('code'));
        System.assertEquals('Status parameter is required', error.get('msg'));
    }

    @IsTest
    static void testUpdateVoucherNotFound() {
        Id fakeId = (Id) '800000000000001AAA';  

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => fakeId,
            'Status' => 'Redeemed'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
    }

    @IsTest
    static void testUpdateVoucherNoChange() {
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id,
            'Status' => 'Issued'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('NO_CHANGE_STATUS', error.get('code'));
        System.assertEquals('No change voucher for status: Issued', error.get('msg'));
    }

    @IsTest
    static void testUpdateVoucherInvalidStatus() {
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id,
            'Status' => 'InvalidStatus'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('NO_STATUS_FOUND', error.get('code'));
        System.assertEquals('No voucher status found for status: InvalidStatus', error.get('msg'));
    }

    @IsTest
    static void testUpdateVoucherWithBlankPropertyCode() {
        // 创建 Voucher
        Voucher testVoucher = new Voucher(
            Status = 'Issued',
            EffectiveDate = System.today(),
            RedeemedDate__c = null,
            RedeemedProperty__c = null,
            UseDate = null
        );
        insert testVoucher;

        // 请求状态为 'Redeemed'，但不传 PropertyCode（或传空字符串）
        Map<String, Object> requestBody = new Map<String, Object>{
            'Id' => testVoucher.Id,
            'Status' => 'Redeemed'
        };
        String jsonBody = JSON.serialize(requestBody);

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        req.params.put('PropertyCode', '');
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(200, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> data = (Map<String, Object>) responseMap.get('data');
        System.assertEquals('Redeemed', data.get('Status'));
    }

    @IsTest
    static void testUpdateVoucherMalformedJson() {
        String invalidJson = '{ "Id": "123", "Status": "Redeemed"';   // 缺少闭合

        RestRequest req = new RestRequest();
        req.requestURI = '/v1/member/voucher';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(invalidJson);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        UpdateVoucherAPI.updateVoucherStatus();
        Test.stopTest();

        RestResponse res = RestContext.response;
        System.assertEquals(400, res.statusCode);
        Map<String, Object> responseMap = (Map<String, Object>) JSON.deserializeUntyped(
            res.responseBody.toString()
        );
        Map<String, Object> error = (Map<String, Object>) responseMap.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'));
        System.assert(error.get('msg').toString().contains('An internal error occurred'));
    }

    @IsTest
    static void testGetPicklistValues() {
        List<String> values = UpdateVoucherAPI.getPicklistValues('Voucher', 'Status');
        System.assert(values != null, 'Picklist values should not be null');
        System.debug('Picklist values: ' + values);
    }
}
@IsTest
private class VoucherNotificationAPIAuthTest {

    private class MockHttpResponseGenerator implements HttpCalloutMock {
        private Integer statusCode;
        private String responseBody;
        private String errorMessage;   

        public MockHttpResponseGenerator(Integer statusCode, String responseBody) {
            this.statusCode = statusCode;
            this.responseBody = responseBody;
        }

        public MockHttpResponseGenerator(String errorMessage) {
            this.errorMessage = errorMessage;
        }

        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            if (errorMessage != null) {
            }
            res.setStatusCode(statusCode);
            if (responseBody != null) {
                res.setBody(responseBody);
            }
            return res;
        }
    }

    private static List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> createTestRequests() {
        VoucherNotificationAPIAuth.NotifyCouponDeliveredItem item = new VoucherNotificationAPIAuth.NotifyCouponDeliveredItem('13800138000');
        item.couponDetails.add(new VoucherNotificationAPIAuth.NotifyCouponDeliveredCouponItem('COUPON001', 2));
        item.couponDetails.add(new VoucherNotificationAPIAuth.NotifyCouponDeliveredCouponItem('COUPON002', 1));
        return new List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>{item};
    }


    @IsTest
    static void testGetAccessToken_Success() {
        String token = 'mock_access_token_123';
        String jsonResponse = '{"access_token":"' + token + '","expires_in":7200}';
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator(200, jsonResponse));

        Test.startTest();
        String result = VoucherNotificationAPIAuth.getAccessToken();
        Test.stopTest();

        System.assertEquals(token, result, '应返回模拟的 access_token');

        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c FROM IntegrationLog__c];
   
        System.assertEquals(0, logs.size(), '成功时不记录日志');
    }

    @IsTest
    static void testGetAccessToken_Non200Response() {
        String errorBody = '{"error":"invalid_client"}';
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator(401, errorBody));

        Test.startTest();
        try {
            VoucherNotificationAPIAuth.getAccessToken();
            System.assert(false, '应抛出CalloutException');
        } catch (CalloutException e) {
            System.assert(e.getMessage().contains('Get token falied: 401'), '异常信息包含状态码');
        }
        Test.stopTest();
        List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), '应插入一条错误日志');
        System.assert(logs[0].ErrorMessage__c == null || logs[0].ErrorMessage__c == '', '非200错误没有异常消息');
    }

    @IsTest
    static void testSendVoucherDeliveredNotification_Success() {
        String successResponse = '{"code":0,"msg":"success"}';
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator(200, successResponse));

        List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> requests = createTestRequests();
        String token = 'mock_token';

        Test.startTest();
        VoucherNotificationAPIAuth.sendVoucherDeliveredNotification(requests, token);
        Test.stopTest();

        List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), '成功时也应记录日志（用于审计）');
        System.assert(logs[0].ErrorMessage__c == null || logs[0].ErrorMessage__c == '');
    }

    @IsTest
    static void testSendVoucherDeliveredNotification_Non200Response() {
        String errorBody = '{"error":"internal error"}';
        Test.setMock(HttpCalloutMock.class, new MockHttpResponseGenerator(500, errorBody));

        List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> requests = createTestRequests();
        String token = 'mock_token';

        Test.startTest();
        try {
            VoucherNotificationAPIAuth.sendVoucherDeliveredNotification(requests, token);
            System.assert(false, '应抛出CalloutException');
        } catch (CalloutException e) {
            System.assert(e.getMessage().contains('Voucher Delivered Notification Failed: 500'), '异常信息包含状态码');
        }
        Test.stopTest();

        List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c FROM IntegrationLog__c];
        System.assertEquals(1, logs.size());
        System.assert(logs[0].ErrorMessage__c == null || logs[0].ErrorMessage__c == '');
    }

    @IsTest
    static void testSendVoucherDeliveredNotification_EmptyList() {
        List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> emptyList = new List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>();
        String token = 'mock_token';

        Test.startTest();
        VoucherNotificationAPIAuth.sendVoucherDeliveredNotification(emptyList, token);
        Test.stopTest();
        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assertEquals(0, logs.size(), '空列表时不记录日志');
    }
}
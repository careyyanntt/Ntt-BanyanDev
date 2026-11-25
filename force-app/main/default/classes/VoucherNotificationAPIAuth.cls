/** 
  * @description: API authentication and notification sending for WeChat Mini Program voucher delivery.
  * @parameter: none (static methods with parameters)
  * @response: 
  *     - getAccessToken(): returns access_token string on success, throws CalloutException on failure.
  *     - sendVoucherDeliveredNotification(): void, throws CalloutException on failure.
  * @modification history:
  * Date         Author                          Description
  * -----------  ------------------------------  -----------------------------------------------
  * 20260525     NTT DATA                        init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - Call VoucherNotificationAPIAuth.getAccessToken() to obtain Bearer token.
  * - Call sendVoucherDeliveredNotification(List<NotifyCouponDeliveredItem>, token) to notify voucher delivery.
  * 
  * @notes: 
  * - All callouts are synchronous; integration logs are inserted asynchronously via @future.
  * - Uses Custom Labels for endpoint URLs, client ID and secret.
  * - Inner classes NotifyCouponDeliveredItem and NotifyCouponDeliveredCouponItem represent request payload.
  */public with sharing class VoucherNotificationAPIAuth {
    private static final String TOKEN_URL = System.Label.WMP_TOKEN_URL;
    private static final String NOTIFY_URL = System.Label.WMP_NOTIFY_URL;
    private static final String CLIENT_ID = System.Label.WMP_CLIENT_ID;
    private static final String CLIENT_SECRET = System.Label.WMP_CLIENT_SECRET;

    public static String getAccessToken() {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(TOKEN_URL);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        String auth = CLIENT_ID + ':' + CLIENT_SECRET;
        req.setHeader('Authorization', 'Basic ' + EncodingUtil.base64Encode(Blob.valueOf(auth)));
        req.setBody('grant_type=client_credentials');
        Http http = new Http();
        HttpResponse res = null;
        String errorMsg = null;
        
        try {
            res = http.send(req);
        } catch (Exception e) {
            errorMsg = e.getMessage();
            insertLogAsync('getAccessToken', 'Outbound', String.valueOf(res.getStatusCode()), req.getBody(), res.getBody(), e.getMessage());
            throw new CalloutException('Get token falied: ' + errorMsg);
        } 

        
        if (res.getStatusCode() == 200) {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            return (String) m.get('access_token');
        } else {
            insertLogAsync('getAccessToken', 'Outbound', String.valueOf(res.getStatusCode()), req.getBody(), res.getBody(), null);
            throw new CalloutException('Get token falied: ' + res.getStatusCode() + ' ' + res.getBody());
        }
    }

    public static void sendVoucherDeliveredNotification(List<NotifyCouponDeliveredItem> requests, String token) {
        if (requests == null || requests.isEmpty()) return;
        String bodyJson = JSON.serialize(requests);
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NOTIFY_URL);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', 'Bearer ' + token);
        req.setBody(bodyJson);

        Http http = new Http();
        HttpResponse res = null;
        String errorMsg = null;
        
        try {
            res = http.send(req);
        } catch (Exception e) {
            errorMsg = e.getMessage();
            insertLogAsync('notifyVoucherDelivered', 'Outbound', String.valueOf(res.getStatusCode()), req.getBody(), res.getBody(), e.getMessage());
            throw new CalloutException('Voucher Delivered Notification Failed: ' + errorMsg);
        }

        insertLogAsync('notifyVoucherDelivered', 'Outbound', String.valueOf(res.getStatusCode()), req.getBody(), res.getBody(), null);
        
        if (res.getStatusCode() != 200) {
            throw new CalloutException('Voucher Delivered Notification Failed: ' + res.getStatusCode() + ' ' + res.getBody());
        }
    }
    
    public class NotifyCouponDeliveredItem {
        public String mobile;
        public List<NotifyCouponDeliveredCouponItem> couponDetails;
        public NotifyCouponDeliveredItem(String mobile) {
            this.mobile = mobile;
            this.couponDetails = new List<NotifyCouponDeliveredCouponItem>();
        }
    }
    
    public class NotifyCouponDeliveredCouponItem {
        public String dcsCouponSetCode;
        public Integer count;
        public NotifyCouponDeliveredCouponItem(String code, Integer cnt) {
            this.dcsCouponSetCode = code;
            this.count = cnt;
        }
    }

    @future
    private static void insertLogAsync(String functionName, String direction, String statusCode,
                                    String requestBody, String responseBody, String errorMsg) {
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName(functionName)
                                                                                .direction(direction)
                                                                                .statusCode(statusCode)
                                                                                .requestBody(requestBody)
                                                                                .responseBody(responseBody)
                                                                                .errorMessage(errorMsg)
                                                                                .build();
        insert log;
    }
}
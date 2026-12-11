/**
 * @description: Notification sending for WeChat Mini Program voucher delivery.
 *               Uses Salesforce standard External Credential + Named Credential
 *               (OAuth 2.0 Client Credentials Flow). Token acquisition, caching and
 *               refresh are handled by Salesforce automatically; no manual token callout.
 *
 * @parameter: see individual methods
 *
 * @response:
 *     - sendVoucherDeliveredNotification(List<NotifyCouponDeliveredItem>): void,
 *       throws CalloutException on failure.
 *
 * @modification history:
 * Date         Author                          Description
 * -----------  ------------------------------  -----------------------------------------------
 * 20260525     NTT DATA                        init for WeChat Mini Program integration project
 * 20261210     -                               migrate to External Credential + Named Credential
 */
public with sharing class VoucherNotificationAPIAuth {
    private static final String NOTIFY_NC = 'callout:WMP_Notify';
    private static final String NOTIFY_PATH = '/promotion-api/common/notify_coupon_delivered';

    public static void sendVoucherDeliveredNotification(List<NotifyCouponDeliveredItem> requests) {
        if (requests == null || requests.isEmpty()) {
            return;
        }

        String bodyJson = JSON.serialize(requests);

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NOTIFY_NC + NOTIFY_PATH);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(bodyJson);

        Http http = new Http();
        HttpResponse res = null;

        try {
            res = http.send(req);
        } catch (Exception e) {
            insertLogAsync(
                'notifyVoucherDelivered',
                'Outbound',
                res != null ? String.valueOf(res.getStatusCode()) : null,
                req.getBody(),
                res != null ? res.getBody() : null,
                e.getMessage()
            );
            throw new CalloutException('Voucher Delivered Notification Failed: ' + e.getMessage());
        }

        insertLogAsync(
            'notifyVoucherDelivered',
            'Outbound',
            String.valueOf(res.getStatusCode()),
            req.getBody(),
            res.getBody(),
            null
        );

        if (res.getStatusCode() != 200) {
            throw new CalloutException(
                'Voucher Delivered Notification Failed: ' + res.getStatusCode() + ' ' + res.getBody()
            );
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
    private static void insertLogAsync(
        String functionName,
        String direction,
        String statusCode,
        String requestBody,
        String responseBody,
        String errorMsg
    ) {
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
            .functionName(functionName)
            .direction(direction)
            .statusCode(statusCode)
            .requestBody(requestBody)
            .responseBody(responseBody)
            .errorMessage(errorMsg)
            .build();
        insert log;
    }
}
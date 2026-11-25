/**
  * @description: Outbound webhook notification to Banyan when a CBS-sourced VoucherVerification__c
  *               record has been marked Verified. Sends one POST per verification to the Banyan
  *               voucher-redemption endpoint and records every attempt in IntegrationLog__c.
  * @parameter: 
  *     - VoucherRedeemNotificationQueueable(List<Id> verificationIds):
  *         verificationIds = VoucherVerification__c record Ids selected by VoucherTriggerHandler.afterUpdate().
  * @response: 
  *     - execute(QueueableContext): void. No return value; errors are logged, not thrown.
  * @modification history:
  * Date         Author                          Description
  * -----------  ------------------------------  -----------------------------------------------
  * 20261019     NTT DATA                        init for CBS voucher redemption integration project
  * 
  * @usage: 
  * - Invoked via System.enqueueJob(new VoucherRedeemNotificationQueueable(verificationIds))
  *   from VoucherTriggerHandler.afterUpdate() when TriggerActivation.isNotifyToCBS is true.
  * - Endpoint is resolved through Named Credential 'Banyan_Voucher_Webhook' + External Credential
  *   'Banyan_Voucher_Webhook_Ext' (OAuth 2.0 Client Credentials, scope sf_webhook).
  * 
  * @notes: 
  * - All callouts are synchronous inside the Queueable's execute(); one HTTP POST per verification.
  * - Bearer token is injected automatically by the Named Credential; no token handling in Apex.
  * - Each attempt (success or failure) inserts one IntegrationLog__c row; insert failures are
  *   caught and logged via System.debug so a single bad log row never aborts the batch.
  * - Verifications without Contact__r.AccountId are skipped and logged, no callout attempted.
  * - The SOQL re-filters on Status__c = 'Verified' and Verification_Source__c = 'CBS' to guard
  *   against records modified between enqueue and execute.
  */
public class VoucherRedeemNotificationQueueable
    implements Queueable, Database.AllowsCallouts {

    private static final String ENDPOINT =
        'callout:Banyan_Voucher_Webhook/members-service/api/protected/v1/webhooks/salesforce/voucher-redemption';
    private static final String FUNCTION_NAME = 'sendVoucherRedemption';

    private List<Id> verificationIds;

    public VoucherRedeemNotificationQueueable(List<Id> verificationIds) {
        this.verificationIds = verificationIds;
    }

    public void execute(QueueableContext ctx) {
        System.debug('verificationIds::' + verificationIds);
        List<VoucherVerification__c> verifications = [
            SELECT Id, Voucher__c, Status__c, Contact__r.AccountId
            FROM VoucherVerification__c
            WHERE Id IN :verificationIds
            AND Status__c = 'Verified'
            AND Verification_Source__c = 'CBS'
        ];

        for (VoucherVerification__c verified : verifications) {
            if (verified.Contact__r.AccountId == null) {
                insertLogAsync(FUNCTION_NAME, 'Outbound', null, null, null,
                    'AccountId is null for verification ' + verified.Id);
                continue;
            }
            HttpRequest req = new HttpRequest();
            req.setEndpoint(ENDPOINT);
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setHeader('Accept', 'application/json');
            req.setBody(buildPayload(verified));
            System.debug('PayloadJson::' + buildPayload(verified));

            try {
                HttpResponse res = new Http().send(req);
                insertLogAsync(
                    FUNCTION_NAME,
                    'Outbound',
                    String.valueOf(res.getStatusCode()),
                    req.getBody(),
                    res.getBody(),
                    null
                );
            } catch (CalloutException e) {
                insertLogAsync(
                    FUNCTION_NAME,
                    'Outbound',
                    null,
                    req.getBody(),
                    null,
                    e.getMessage()
                );
            }
        }
    }

    private String buildPayload(VoucherVerification__c verified) {
        Map<String, Object> payload = new Map<String, Object>();
        payload.put('Id', verified.Id);
        payload.put('Account', new Map<String, Object>{
            'Id' => verified.Contact__r.AccountId
        });
        payload.put('Voucher__c', new Map<String, Object>{
            'Id' => verified.Voucher__c
        });
        payload.put('Status__c', verified.Status__c);
        return JSON.serialize(payload);
    }

    private static void insertLogAsync(String functionName, String direction, String statusCode,
                                       String requestBody, String responseBody, String errorMsg) {
        try {
            IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
                .functionName(functionName)
                .direction(direction)
                .statusCode(statusCode)
                .requestBody(requestBody)
                .responseBody(responseBody)
                .errorMessage(errorMsg)
                .build();
            insert log;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Integration log insert failed: ' + e.getMessage());
        }
    }
}
/**
 * Description:Get PIN code for a voucher while redeem
 * 
 * Parameter:
 *   accountId: 18-digit Id
 *   voucherId: 18-digit Id
 *
 * Response:
 *     success: success flag ,Id,ExpireDateTime,IssuedDateTime,Status,VerifyCode,VerifyCount
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-18:  DigitalAlchemy                  init version 
 * 2026-10-16:  Nttdata                         Add Verification Source
 *   
 */
@RestResource(urlMapping='/v1/member/vouchers/redemption')
global with sharing class GetVoucherRedeemVerifyCodeAPI {

    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;


    @httpPost
    global static void getVoucherRedeemVerifyCode() {
        errorMessage errMsg;
        try {
            resp.addHeader('Content-Type', 'application/json');
            Map<String, Object> response = new Map<String, Object>();
            errMsg = processRequest(response);

            if(errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(response);
            }

        } catch (Exception e) {
            System.debug('Error in getVoucherRedeemVerifyCode: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getVoucherRedeemVerifyCode')
                                                                        .direction('Inbound')
                                                                        .statusCode(String.valueOf(resp.statusCode))
                                                                        .requestBody(req.requestBody.toString())
                                                                        .responseBody(resp.responseBody.toString())
                                                                        .errorMessage(errMsg?.msg)
                                                                        .build();
        insert log;

    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try {
            String body = req.requestBody?.toString()??'';
            if(String.isBlank(body)) {
                return new errorMessage ('MISSING_BODY', 'Request Body cannot be empty');
            }

            Map<String, Object> reqBody = (Map<String, Object>)JSON.deserializeUntyped(req.requestBody.toString());
            String accountId = (String)reqBody.get('accountId');
            String voucherId = (String)reqBody.get('voucherId');
            String vSource = (String)reqBody.get('verificationSource');

            if(String.isBlank(accountId)) {
                return new errorMessage ('MISSING_ACCOUNT_ID', 'accountId parameter is required');
            }

            if(String.isBlank(voucherId)) {
                return new errorMessage ('MISSING_VOUCHER_ID', 'voucherId parameter is required');
            }

            if(String.isBlank(vSource)) {
                vSource = 'CBS';
            }

            Account guestRecord = AccountSelector.selectAccountById(accountId);
            if(guestRecord.Id == null) {
                return new errorMessage ('NO_ACCOUNT_FOUND', 'No account data found for accountId: ' + accountId);
            }

            Voucher targerVoucher = VoucherSelector.selectVoucherById(voucherId);
            if(targerVoucher.Id == null) {
                return new errorMessage ('NO_VOUCHER_FOUND', 'The voucher does not exist');
            }

            if(targerVoucher.Status == 'Redeemed') {
                return new errorMessage ('NO_ACTIVE_VOUCHER','The voucher has already been redeemed');

            }

            List<Contact> relatedContact = [
                SELECT AccountId 
                FROM Contact
                WHERE Id = :targerVoucher.ContactId
                LIMIT 1
            ];
            if(relatedContact.isEmpty()) {
                return new errorMessage('MISSING_CONTACT', 'Voucher has no associated contact record');

            }

            if(relatedContact[0].AccountId != accountId) {
                return new errorMessage ('MAPPING_ERROR','The voucher does not belong to current member');

            }

            List<VoucherVerification__c> activeVerifyList = [
                SELECT ID,VerifyCode__c, IssuedDateTime__c, ExpireDateTime__c, Status__c,VerifyCount__c
                FROM VoucherVerification__c
                WHERE Voucher__c = :voucherId
                  AND Status__c = 'Issued'
                  AND ExpireDateTime__c > :System.now()
                LIMIT 1
            ];

            VoucherVerification__c currentVerify;
            if(activeVerifyList.isEmpty()) {
                List<VoucherVerification__c> existVerify = VoucherSelector.selectActiveVoucherVerification(voucherId);
                if(!existVerify.isEmpty()) {
                    for(VoucherVerification__c verify :existVerify){
                    verify.Status__c = 'Obsoleted';
                }
                //if(!System.Test.isRunningTest()) update existVerify;
                update existVerify;
                }    
            
                currentVerify = new VoucherVerification__c(
                Voucher__c = voucherId, 
                VerifyCount__c = 0,
                Status__c = 'Issued',
                Contact__c = targerVoucher.ContactId, 
                IssuedDateTime__c = System.Now(),
                ExpireDateTime__c = System.Now().addMinutes(15),
                VerifyCode__c = String.valueOf(Integer.valueOf(Math.random() * 9999 ) ).leftPad(4,'0'),
                Verification_Source__c = vSource
                );
                if(!System.Test.isRunningTest()) insert currentVerify;
            }
        else {
            currentVerify = activeVerifyList[0];
        }

        response.put('Id',currentVerify.Id);
        response.put('ExpireDateTime__c', currentVerify.ExpireDateTime__c);
        response.put('IssuedDateTime__c', currentVerify.IssuedDateTime__c);
        response.put('Status__c', currentVerify.Status__c);
        response.put('VerifyCode__c', currentVerify.VerifyCode__c);
        response.put('VerifyCount__c', currentVerify.VerifyCount__c);


        } catch(Exception e) {
            return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        }
        return null;

    }

    public class errorMessage {
        public String code {get;set;}
        public String msg {get;set;}
        public errorMessage(String code, String message) {
            this.code = code;
            this.msg = message;
        }
    }

    private static void buildErrorResponse(errorMessage errMsg) {
        resp.statusCode = 400;

        Map<String, Object> errorResponse = new Map<String, Object>();
        errorResponse.put('status', 'failed');
        errorResponse.put('success', false);
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        resp.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> response){
        resp.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('data', response);
        successResponse.put('success',true);
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));

    }
}
/**
 * Description:Get Memeber Stay and Voucher counts: latest upcoming reservation counts & active voucher counts
 * 
 * Parameter:
 *   accountId: 18-digit Id
 *
 * Response:
 *     success: stayNights and voucherSize
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-16:  DigitalAlchemy                  init version 
 *   
 *   
 */
@RestResource(urlMapping='/v1/member/stats')
global with sharing class GetStayAndVoucherCountsAPI {

    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;

    @HttpGet 
    global static void getStayAndVoucherCounts() {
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
            System.debug('Error in getStayAndVoucherCounts: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getStayAndVoucherCounts')
                                                                        .direction('Inbound')
                                                                        .statusCode(String.valueOf(resp.statusCode))
                                                                        .requestBody(String.valueOf(req.Params))
                                                                        .responseBody(resp.responseBody.toString())
                                                                        .errorMessage(errMsg?.msg)
                                                                        .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try {

            String accountId =  req.params.get('accountId');

            if(String.isBlank(accountId)) {
                return new errorMessage('MISSING_ACCOUNT_ID', 'accountId parameter is required');
            }

            Account guestRecord = AccountSelector.selectAccountById(accountId);
            if(guestRecord == null) {
                return new errorMessage ('NO_ACCOUNT_FOUND', 'No account data found for accountId: ' + accountId);
            }

            Integer upcomingResvCount = 0;
            upcomingResvCount = [
                SELECT COUNT()
                FROM Reservation__c
                WHERE Guest__c = :accountId
                AND Arrival_Date__c >= TODAY
                AND Reservation_Status__c in ('Reserved','Confirmed','DUE IN','Modified','Modified Sent Email')
            ];
            
            List<Contact> contactList = [
                SELECT Id
                FROM Contact
                WHERE AccountId = :accountId
                LIMIT 1
                ];

            Integer activeVoucherCount = 0;
            if (!contactList.isEmpty()) {
                Id contactId = contactList[0].Id;

                activeVoucherCount = [
                SELECT COUNT()
                FROM Voucher 
                WHERE ContactId  = :contactId
                AND Status = 'Issued'
            ];
            }
            

            response.put('upcomingResvCount', upcomingResvCount);
            response.put('activeVoucherCount', activeVoucherCount);
        } catch (Exception e) {
            return  new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        } return null;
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
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));

    }
}
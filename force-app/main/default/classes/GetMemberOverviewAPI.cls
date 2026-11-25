/**
 * Description:Get Memeber Overview: latest upcoming reservation & active voucher count
 * 
 * Parameter:
 *   accountId: 18-digit Id
 *
 * Response:
 *     success: latest upcoming reservation object(null if no upcoming), active voucher count(number, return 0 if no active vouchers)
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-15:  DigitalAlchemy                  init version 
 *   
 *   
 */
@RestResource(urlMapping='/v1/member/overview')
global with sharing class GetMemberOverviewAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;

    @HttpGet
    global static void getMemberOverview() {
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
        System.debug('Error in getMemberOverview: ' + e.getMessage());
        errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        buildErrorResponse(errMsg);
        
    }

    IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getMemberOverview')
                                                                        .direction('Inbound')
                                                                        .statusCode(String.valueOf(resp.statusCode))
                                                                        .requestBody(String.valueOf(req.Params))
                                                                        .responseBody(resp.responseBody.toString())
                                                                        .errorMessage(errMsg?.msg)
                                                                        .build();
    insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response){
        try{
            String accountId = req.params.get('accountId');

            if(String.isBlank(accountId)){
                return new errorMessage('MISSING_ACCOUNT_ID', 'accountId parameter is required');
            }

            Account guestRecord = AccountSelector.selectAccountById(accountId);
            if (guestRecord == null) {
                return new errorMessage('NO_ACCOUNT_FOUND', 'No account data found for accountId: ' + accountId);
            }
            
            List<Reservation__c> resvList  = [
                SELECT Id,
                       Property__r.SynxisPropertyCode__c,
                       Property__r.Hotel_Id__c,
                       Property__r.Name,
                       Arrival_Date__c,
                       Departure_Date__c,
                       BookingEngineConfirmNo__c
                FROM Reservation__c
                WHERE Guest__c = :accountId
                  AND Arrival_Date__c >= TODAY
                  AND Computed_Reservation_Status__c = 'Reserved'
                ORDER BY Arrival_Date__c ASC
                LIMIT 1
            ];

            Map<String, Object> reservationMap = null;
            if (!resvList.isEmpty()) {
                Reservation__c latestResv = resvList[0];
                reservationMap = new Map<String, Object>();
                reservationMap.put('hotelId', latestResv.Property__r.SynxisPropertyCode__c);
                reservationMap.put('hotelCode', latestResv.Property__r.Hotel_Id__c);
                reservationMap.put('hotelName', latestResv.Property__r.Name);
                reservationMap.put('checkInDate', latestResv.Arrival_Date__c);
                reservationMap.put('checkOutDate', latestResv.Departure_Date__c);
                reservationMap.put('confirmationNumber', latestResv.BookingEngineConfirmNo__c);
            }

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

            response.put('reservation', reservationMap);
            response.put('activeVoucherCount', activeVoucherCount);
        } catch (Exception e) {
            return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    public class errorMessage{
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
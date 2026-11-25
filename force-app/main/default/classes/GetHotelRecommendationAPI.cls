/**
 * Description:Get Memeber Recommended Hotels
 * 
 * Parameter:
 *   memberId: 18-digit accountId
 *
 * Response:
 *   success: recommendedHotels Array
 *   error:   error code and error message
 * 
 * Notes:
 * - currently recommend the same list of hotels.
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-11:  DigitalAlchemy                  init version 
 *   
 *    
 */
@RestResource(urlMapping='/v1/member/recommendation')
global with sharing class GetHotelRecommendationAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;

    @HttpGet
    global static void getHotelRecommendation() {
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
        System.debug('Error in getHotelRecommendation: ' + e.getMessage());
        errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        buildErrorResponse(errMsg);
        
    }

    IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getHotelRecommendation')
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
            String accountId = req.params.get('memberId');

            if(String.isBlank(accountId)){
                return new errorMessage('MISSING_MEMBER_ID', 'memberId parameter is required');
            }

            Account guestRecord = AccountSelector.selectAccountById(accountId);
            if (guestRecord == null) {
                return new errorMessage('NO_ACCOUNT_FOUND', 'No account data found for memberId: ' + accountId);
            }

            List<Recommended_hotel__c> hotellist = [
                SELECT  Hotel_ID__c,Display_Order__c
                FROM Recommended_Hotel__c
                ORDER BY Display_Order__c ASC
            ];

            List<Map<String,Object>> recommendedHotels  = new List<Map<String,Object>>();
            for (Recommended_Hotel__c hotel: hotellist) {
                Map<String, Object> item = new Map<String, Object>();
                item.put('display_order',hotel.Display_Order__c);
                item.put('hotelId',hotel.Hotel_ID__c);
                recommendedHotels.add(item);
            }

            response.put('recommendedHotels',recommendedHotels);

        }
        catch (Exception e) {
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
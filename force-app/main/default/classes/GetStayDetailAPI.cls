/** 
  * @description: query stay detail
  * @parameter:
  *     accountId: 18-digit Id
  *     ReservationId: Reservation__c record Id
  * @response:
  *     success: stay detail object
  *     error:  error msg;
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260816     DigitalAlchemy                 init for stay detail endpoint
  * 20260914     DigitalAlchemy                 add field Total_Rate_Amount__c, Cancellation_Number__c
  * 
  * @usage: 
  * - Query single reservation stay detail by accountId and ReservationId
  * 
  * @notes: 
  * - GET API, two required URL params: accountId, ReservationId
  */
@RestResource(urlMapping='/v1/member/stays/detail')
global with sharing class GetStayDetailAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;
    
    @httpGet
    global static void GetStayDetail() {
        errorMessage errMsg;
        try {
            resp.addHeader('Content-Type', 'application/json');
            Map<String, Object> response = new Map<String, Object>();
            errMsg = processRequest(response);

            if (errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(response);
            }
        } catch (Exception e) {
            System.debug('Error in getStayDetail: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        SObjectType sObjType = Schema.getGlobalDescribe().get('IntegrationLog__c');
        DescribeFieldResult fieldDesc = sObjType.getDescribe().fields.getMap().get('ResponseBody__c')?.getDescribe();
        Integer maxLen = fieldDesc.getLength();
        String responseBodyStr = resp.responseBody.toString();
        if (responseBodyStr.length() > maxLen) {
            responseBodyStr =  responseBodyStr.substring(0, maxLen);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getStayDetail')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.valueOf(resp.statusCode))
                                                                                .requestBody(String.valueOf(req.Params))
                                                                                .responseBody(responseBodyStr)
                                                                                .errorMessage(errMsg?.msg)
                                                                                .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try {
            String accountId = req.params.get('accountId');
            String reservationId = req.params.get('reservationId');
            
            if (String.isBlank(accountId) || String.isBlank(reservationId)) {
                return new errorMessage('MISSING_PARAMETER', 'Both accountId and reservationId are required');
            }


            String soql = 'SELECT Id, Property__r.Name, Property__r.Hotel_Id__c, Property__r.SynxisPropertyCode__c, Arrival_Date__c, Departure_Date__c, '
                + 'Adult_Count__c, Child_Count__c, Rate_Amount__c, TotalUSD__c, Rate_Currency__c, Room_Type__c, '
                + 'Confirmation_Id__c, CancellationCode__c, First_Name_Formatted__c, Last_Name_Formatted__c, '
                + 'Email_Formatted__c, BookingEmailFormatted__c, Phone_Number_Formatted__c, Country_Code__c,  '
                + 'Reservation_Status__c, Total_Rate_Amount__c,Cancellation_Number__c,BookingEngineConfirmNo__c,Source_Code__c,'
                + '(SELECT Rate_Code__c, Rate_Currency__c, Reservation_Line_Item_Date__c, Total_Rate_Before_Tax__c '
                + 'FROM Reservation_Line_Items__r) '
                + 'FROM Reservation__c '
                + 'WHERE Id = :reservationId AND Guest__c = :accountId';
            
            List<Reservation__c> resList = Database.query(soql);
            if (resList.isEmpty()) {
                return new errorMessage('DATA_NOT_FOUND', 'Reservation record not found for given accountId and ReservationId');
            }
            Reservation__c res = resList[0];

            Map<String, Object> detailMap = new Map<String, Object>();

            List<Map<String, Object>> lineItemList = new List<Map<String, Object>>();
            detailMap.put('Cancellation_Number__c', res.Cancellation_Number__c);
            if(res.Reservation_Line_Items__r != null){
                for (Reservation_Line_Item__c line : res.Reservation_Line_Items__r) {
                    Map<String, Object> lineMap = new Map<String, Object>();
                    lineMap.put('Total_Rate_Before_Tax__c', line.Total_Rate_Before_Tax__c);
                    lineMap.put('Reservation_Line_Item_Date__c', line.Reservation_Line_Item_Date__c);
                    lineMap.put('Rate_Currency__c', line.Rate_Currency__c);
                    lineMap.put('Rate_Code__c', line.Rate_Code__c);
                    
                    lineItemList.add(lineMap);
                }
            }
            detailMap.put('Reservation_Line_Item__c', lineItemList);

            
            detailMap.put('Reservation_Status__c', res.Reservation_Status__c);
            //detailMap.put('Country_Name__c', res.Country_Name__c);
            detailMap.put('Country_Code__c', res.Country_Code__c);
            detailMap.put('Phone_Number_Formatted__c', res.Phone_Number_Formatted__c);
            detailMap.put('BookingEmailFormatted__c', res.BookingEmailFormatted__c);
            detailMap.put('Email_Formatted__c', res.Email_Formatted__c);
            detailMap.put('Last_Name_Formatted__c', res.Last_Name_Formatted__c);
            detailMap.put('First_Name_Formatted__c', res.First_Name_Formatted__c);
            detailMap.put('CancellationCode__c', res.CancellationCode__c);
            detailMap.put('Confirmation_Id__c', res.Confirmation_Id__c);
            detailMap.put('Room_Type__c', res.Room_Type__c);
            detailMap.put('Rate_Currency__c', res.Rate_Currency__c);
            detailMap.put('Total_Rate_Amount__c', res.Total_Rate_Amount__c);
            detailMap.put('TotalUSD', res.TotalUSD__c);
            detailMap.put('Rate_Amount__c', res.Rate_Amount__c);
            detailMap.put('Child_Count__c', res.Child_Count__c);
            detailMap.put('Adult_Count__c', res.Adult_Count__c);
            detailMap.put('Departure_Date__c', res.Departure_Date__c);
            detailMap.put('Arrival_Date__c', res.Arrival_Date__c);
            detailMap.put('Property__r.Hotel_Id__c', res.Property__r?.Hotel_Id__c);
            detailMap.put('Property__r.Name', res.Property__r?.Name);
            detailMap.put('Property__r.SynxisPropertyCode__c', res.Property__r?.SynxisPropertyCode__c);
            detailMap.put('BookingEngineConfirmNo__c', res.BookingEngineConfirmNo__c);
            if (res.Source_Code__c == 'BTW') {
                detailMap.put('is_synxis_booking', true);
            } else {
                detailMap.put('is_synxis_booking', false);
            }
            detailMap.put('Id', res.Id);

            response.put('data', detailMap);
        }
        catch (Exception e) {
            return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    public class errorMessage {
        public String code {get;set;}
        public String msg {get;set;}
        public errorMessage (String code, String msg) {
            this.code = code;
            this.msg = msg;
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

    private static void buildSuccessResponse(Map<String, Object> response) {
        resp.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('data', response);
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }
}
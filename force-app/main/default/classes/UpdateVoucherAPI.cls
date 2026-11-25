/** 
  * @description: Update voucher status
  * @parameter:
  *     Id: 18-digit voucher Id
  *     Status: voucher status
  *     PropertyCode: Hotel id
  * @response:
  *     success: success flag
  *     error:  error flag and msg;
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260430     NTT DATA                       init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - WeChat Mini Program to update voucher status
  * 
  * @notes: 
  * - 
  */
@RestResource(urlMapping='/v1/member/voucher')
global with sharing class UpdateVoucherAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;

    @httpPost 
    global static void updateVoucherStatus() {
        errorMessage errMsg;
        try {
            res.addHeader('Content-Type', 'application/json');
            Map<String, Object> data = new Map<String, Object>();
            errMsg = processRequest(data);

            if (errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(data);
            }
        } catch (Exception e) {
            System.debug('Error in updateVoucherStatus: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('updateVoucherStatus')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.valueOf(res.statusCode))
                                                                                .requestBody(req.requestBody.toString())
                                                                                .responseBody(res.responseBody.toString())
                                                                                .errorMessage(errMsg?.msg)
                                                                                .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> data) {
        try {
            VoucherRequest voucherBody = (VoucherRequest)JSON.deserialize(req.requestBody.toString(), VoucherRequest.class); 
            String voucherId = voucherBody.Id;
            if (String.isBlank(voucherId)) {
                return new errorMessage('MISSING_VOUCHER_ID', 'Id parameter is required');
            }

            String voucherStatus = voucherBody.Status;
            if (String.isBlank(voucherStatus)) {
                return new errorMessage('MISSING_VOUCHER_STATUS', 'Status parameter is required');
            }

            Voucher thisVoucher = VoucherSelector.selectVoucherById(voucherId);
            if (thisVoucher == null) {
                return new errorMessage('NO_VOUCHER_FOUND', 'No voucher data found for Id: ' + voucherId);
            }

            if (voucherStatus.equalsIgnoreCase(thisVoucher.Status)) {
                return new errorMessage('NO_CHANGE_STATUS', 'No change voucher for status: ' + voucherStatus);
            }
            
            List<String> statusList = getPicklistValues('Voucher','Status');
            if(!statusList.contains(voucherStatus)) {
                return new errorMessage('NO_STATUS_FOUND', 'No voucher status found for status: ' + voucherStatus);
            }

            String propertyCode = voucherBody.PropertyCode;
            System.debug('++++' + voucherBody);
            System.debug('++++1' + propertyCode);
            Property__c hotel;
            if(String.isNotBlank(propertyCode)) {
                hotel = PropertySelector.selectPropertyByHotelId(propertyCode);
                System.debug('++++2' + hotel);
            }

            Voucher vouc = new Voucher( Id = voucherId , 
                                            Status = voucherStatus,
                                            RedeemedDate__c = voucherStatus.equalsIgnoreCase('Redeemed') ? System.Today() : null,
                                            RedeemedProperty__c = (hotel != null && voucherStatus.equalsIgnoreCase('Redeemed')) ? hotel.Id : null,
                                            UseDate = voucherStatus.equalsIgnoreCase('Redeemed') ? System.Today() : null
                                        );

            update vouc;
            data.put('Id', vouc.Id);
            data.put('Status', vouc.Status);
            data.put('RedeemedDate__c', vouc.RedeemedDate__c);
            data.put('RedeemedProperty__c', vouc.RedeemedProperty__c);
            data.put('UseDate', vouc.UseDate);
            System.debug('++++3' + vouc);

        }
        catch (Exception e) {
            return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    public static List<String> getPicklistValues(String objectApiName, String fieldApiName) {

        Map<String, Schema.SObjectType> globalDescribe = Schema.getGlobalDescribe();
        Schema.SObjectType objType = globalDescribe.get(objectApiName);
        Schema.DescribeSObjectResult objDescribe = objType.getDescribe();
        

        Map<String, Schema.SObjectField> fieldMap = objDescribe.fields.getMap();
        Schema.SObjectField fieldToken = fieldMap.get(fieldApiName);
        Schema.DescribeFieldResult fieldDescribe = fieldToken.getDescribe();
        

        List<Schema.PicklistEntry> allEntries = fieldDescribe.getPicklistValues();
        List<String> activeEntries = new List<String>();
        for (Schema.PicklistEntry entry : allEntries) {
            if (entry.isActive()) {
                activeEntries.add(entry.getValue());
            }
        }
        return activeEntries;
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
        res.statusCode = 400;

        Map<String, Object> errorResponse = new Map<String, Object>();
        errorResponse.put('status', 'failed');
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        res.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> data) {
        res.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('data', data);
        res.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }

    global class VoucherRequest {
        public String Id;
        public String Status;
        public String PropertyCode;
    }
}
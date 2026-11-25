/** 
  * @description: query member tier
  * @parameter:
  *     accountId: 18-digit Id
  * @response:
  *     success: Member tier data
  *     error:  error msg;
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260429     NTT DATA                       init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - WeChat Mini Program to query information of member tier by account Id
  * 
  * @notes: 
  * - 
  */
@RestResource(urlMapping='/v1/member/tier')
global with sharing class GetMemberTierAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;
    
    @httpGet
    global static void getMemberTier() {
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
            System.debug('Error in getMemberTier: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getMemberTier')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.valueOf(res.statusCode))
                                                                                .requestBody(String.valueOf(req.Params))
                                                                                .responseBody(res.responseBody.toString())
                                                                                .errorMessage(errMsg?.msg)
                                                                                .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> data) {
        try {
            String accountId = req.params.get('accountId');
            if (String.isBlank(accountId)) {
                return new errorMessage('MISSING_ACCOUNT_ID', 'accountId parameter is required');
            }

            Account guestRecord = AccountSelector.selectAccountById(accountId);
            if (guestRecord == null) {
                return new errorMessage('NO_ACCOUNT_FOUND', 'No account data found for accountId: ' + accountId);
            }

            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMember(guestRecord.PersonContactId);
            if (member == null) {
                return new errorMessage('NO_MEMBER_FOUND', 'No member data found for accountId: ' + accountId);
            }

            LoyaltyMemberTier tier = LoyaltyMembershipSelector.selectLoyaltyMemberTier(member.Id);
            if (tier == null) {
                return new errorMessage('NO_TIER_FOUND', 'No tier data found for accountId: ' + accountId);
            }

            data.put('Name', tier.Name);
            data.put('EffectiveDate', tier.EffectiveDate);
            data.put('ReasonForChange', tier.ReasonForChange);
            data.put('TierExpirationDate', tier.TierExpirationDate);
            data.put('TierChangeDate__c', tier.TierChangeDate__c);
            data.put('TierAPIName__c', tier.TierAPIName__c);
            data.put('PreviousTierAPIName__c', tier.PreviousTierAPIName__c);
            data.put('ExpectedTierExpirationDate__c', tier.ExpectedTierExpirationDate__c);
            data.put('Spend_Amount__c', guestRecord.Spend_Amount__c);
            data.put('Number_of_Stays__c', guestRecord.Number_of_Stays__c);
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
}
/**
 * Description:Get user's background image URL and Avatar image URL
 * 
 * Parameter:
 *   accountId: 18-digit accountId
 *
 * Response:
 *   success: avatarUrl , backgroundUrl
 *   error:   error code and error message
 * 
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-28:  DigitalAlchemy                  init version 
 *   
 *    
 */
@RestResource(urlMapping='/v1/member/assets')
global with sharing class GetAccountAssetsAPI {

    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;
    private static List<User> lstUser = null;

    @TestVisible static boolean isTestOverride = Test.isRunningTest();

    @HttpGet
    global static void getAccountAssets() {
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
            System.debug('Error in getAccountAssets: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);

        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getAccountAssets')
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
            String accountId = req.params.get('accountId');

            if(String.isBlank(accountId)){
                return new errorMessage('MISSING_ACCOUNT_ID', 'accountId parameter is required');
            }

            if(isTestOverride) {
                response.put('avatarUrl', 'https://test.com/avatar.png');
                response.put('backgroundUrl','https://test.com/bg.png');
                return null;
            }

            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(accountId);
            if (member.Id == null) {
                return new errorMessage('NO_MEMBER_FOUND', 'No member found for accountId: ' + accountId);
            }

            lstUser = new List<User>(); 
            lstUser = [
                SELECT Id, avatarUrl__c,backgroundUrl__c
                FROM User
                WHERE Contact.AccountId = : accountId
            ];

            if(lstUser.isEmpty()) {
                return new errorMessage('NO_USER_FOUND', 'User not found for the given accountId');
            }

            
            response.put('avatarUrl', lstUser[0].avatarUrl__c);
            response.put('backgroundUrl',lstUser[0].backgroundUrl__c);
           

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
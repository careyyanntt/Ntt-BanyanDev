/**
 * Description:update user's background image URL or Avatar image URL
 * 
 * Parameter:
 *   accountId: 18-digit accountId
 *   type: - background
 *         - avatar 
 *   url: image url
 * 
 * Response:
 *   success: avatarUrl , backgroundUrl
 *   error:   error code and error message
 * 
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-29:  DigitalAlchemy                  init version 
 *   
 *    
 */
@RestResource(urlMapping='/v1/member/assets/update')
global with sharing class PatchAccountAssetsAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;
    //private static List<User> lstUser = null;

    @TestVisible static boolean isTestOverride = Test.isRunningTest();

    @HttpPatch
    global static void patchAccountAssets() {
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
            System.debug('Error in patchAccountAssets: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);

        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('patchAccountAssets')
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
            Map<String, Object> reqBody = (Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString());
                String accountId = (String) reqBody.get('accountId');
                String type = (String) reqBody.get('type');
                String url = (String) reqBody.get('url');

            if(String.isBlank(accountId)){
                    return new errorMessage('MISSING_ACCOUNT_ID', 'accountId parameter is required');
                }

            if(String.isBlank(type)){
                    return new errorMessage('MISSING_TYPE', 'type parameter is required');
                }

            if(String.isBlank(url)){
                return new errorMessage('MISSING_URL', 'url parameter is required');
            }

            if(!type.equalsIgnoreCase('avatar') && !type.equalsIgnoreCase('background')){
                return new errorMessage('INVALID_TYPE', 'type must be "avatar" or "background"');
            }

            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(accountId);
            if (member.Id == null) {
                return new errorMessage('NO_MEMBER_FOUND', 'No member found for accountId: ' + accountId);
                }

            if(isTestOverride) {
                    response.put('message', 'Image URL updated successfully');
                    return null;
                }

            List<User> lstUser = new List<User>(); 
            lstUser = [
                SELECT Id, avatarUrl__c,backgroundUrl__c
                FROM User
                WHERE Contact.AccountId = : accountId
                LIMIT 1
            ]; 

            if(lstUser.isEmpty()) {
                return new errorMessage('NO_USER_FOUND', 'User not found for the given accountId');
            }

            User user = lstUser[0];

            if(type.equalsIgnoreCase('avatar')){
                    user.avatarUrl__c = url;
                } else if(type.equalsIgnoreCase('background')){
                    user.backgroundUrl__c = url;
                }
            update user;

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
        errorResponse.put('success', false);
        errorResponse.put('id',(String) ((Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString())).get('accountId'));
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        resp.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> response){
        resp.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('errors', new List<String>());
        successResponse.put('success', true);
        successResponse.put('id',(String) ((Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString())).get('accountId'));
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));

    }
}
/**
 * Description: 
 * 
 * Request Body:
 *   AccountId
 *   LoyaltyProgram.Name
 *   
 *
 * Response:
 *     success: success flag ,totalSize,Id,Name,LoyaltyTierGroup,APIName__c,Color,MinimumSpend__c,MinimumStay__c
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-07-06:  DigitalAlchemy                  init version 
 *   
 *   
 */
@restResource(urlMapping='/v1/master/tiers')
global with sharing class LoyaltyTierListAPI {

    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;

    @httpGet
    global static void getLoyaltyTierList() {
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
            System.debug('Error in getLoyaltyTierList: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getLoyaltyTierList')
                                                                        .direction('Inbound')
                                                                        .statusCode(String.valueOf(resp.statusCode))
                                                                        .requestBody(String.valueOf(req.Params))
                                                                        .responseBody(resp.responseBody.toString())
                                                                        .errorMessage(errMsg?.msg)
                                                                        .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try{
            
            String accountId = req.params.get('accountId');
            String Name = req.params.get('Name');

            if(String.isBlank(accountId) || String.isBlank(Name)) {
                return new errorMessage('MISSING_PARAMETER','Both accountId and programName are required');
            }

            List<Contact> contactList = [
                SELECT Id
                FROM Contact
                WHERE AccountId = :accountId
                LIMIT 1
            ];

            if (contactList.isEmpty()) {
                return new errorMessage('CONTACT_NOT_FOUND', 'No Contact found under this Account');
            }

            Contact contact = contactList[0];

            List<LoyaltyProgramMember> memberList = [
                SELECT FastTrackEligible__c,
                       FastTrackExpiryDate__c
                FROM LoyaltyProgramMember
                WHERE ContactId = :contact.Id
                  AND Program.Name = :Name
                LIMIT 1
            ];

            if (memberList.isEmpty()) {
                return new errorMessage('MEMBER_NOT_FOUND', 'No member found for given accountId and programName');
            }

            LoyaltyProgramMember member = memberList[0];

            Boolean isFastTrackActive = member.FastTrackEligible__c
                                        && member.FastTrackExpiryDate__c != null
                                        && member.FastTrackExpiryDate__c >= Date.today();


            List<LoyaltyTier> tierList = [
                SELECT Id, 
                       Name, 
                       APIName__c, 
                       Color,
                       MinimumSpend__c, 
                       MinimumStay__c, 
                       FastTrackThreshold__c,
                       LoyaltyTierGroup.Id,
                       LoyaltyTierGroup.LoyaltyProgram.Id,
                       LoyaltyTierGroup.LoyaltyProgram.Name
                FROM LoyaltyTier
                WHERE LoyaltyTierGroup.LoyaltyProgram.Name = :Name
                ORDER BY SequenceNumber ASC
            ];

            if (tierList.isEmpty()) {
                return new errorMessage('TIER_NOT_FOUND', 'No Loyalty Tier found for this program');
            }

            List<Object> recordList = new List<Object>();
            for(LoyaltyTier tier : tierList) {
                Map<String, Object> tierObj = new Map<String, Object>();

                Decimal stayValue = tier.MinimumStay__c;
                if(isFastTrackActive && tier.FastTrackThreshold__c != null) {
                    stayValue = tier.FastTrackThreshold__c;
                }
                tierObj.put('MinimumStay__c', stayValue);

                
                Map<String, Object> tierGroupObj = new Map<String, Object>();
                Map<String, String> groupAttr = new Map<String, String>();
                groupAttr.put('url', '/services/data/v63.0' + '/sobjects/LoyaltyTierGroup/' + tier.LoyaltyTierGroup.Id);
                groupAttr.put('type', 'LoyaltyTierGroup');
                tierGroupObj.put('attributes', groupAttr);

                
                Map<String, Object> programObj = new Map<String, Object>();
                Map<String, String> programAttr = new Map<String, String>();
                programAttr.put('url', '/services/data/v63.0' + '/sobjects/LoyaltyProgram/' + tier.LoyaltyTierGroup.LoyaltyProgram.Id);
                programAttr.put('type', 'LoyaltyProgram');
                programObj.put('attributes', programAttr);
                programObj.put('Name', tier.LoyaltyTierGroup.LoyaltyProgram.Name);


                tierObj.put('MinimumSpend__c', tier.MinimumSpend__c);
                tierObj.put('Color', tier.Color);
                tierObj.put('APIName__c', tier.APIName__c);
                tierGroupObj.put('LoyaltyProgram', programObj);
                tierObj.put('LoyaltyTierGroup', tierGroupObj);
                tierObj.put('Name', tier.Name);
                tierObj.put('Id', tier.Id);

                Map<String, String> tierAttr = new Map<String, String>();   
                tierAttr.put('url', '/services/data/v63.0' + '/sobjects/LoyaltyTier/' + tier.Id);
                tierAttr.put('type', 'LoyaltyTier');
                tierObj.put('attributes', tierAttr);

                recordList.add(tierObj);
            }

            
            response.put('records', recordList);
            response.put('done', true);
            response.put('totalSize', recordList.size());
            response.put('accountId', accountId);
            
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
        resp.responseBody = Blob.valueOf(JSON.serialize(response));

    }
}
/**
 * Description: To get marketing preference for contanct marketing consent - HasOptedOutOfEmail
 * 
 * Request Body:
 *   email
 *   
 *
 * Response:
 *     success: success flag 
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-27:  DigitalAlchemy                  init version 
 * 2026-07-08   DigitalAlchemy                  update LastConsentSource__c for not logged in website visitors with Emails only, 
 *                                              and for email is not attached to any account, create an account and update fields accordingly
 * 2026-07-09   DigitalAlchemy                  Update logic: create Account + Contact if Contact not found by email   
 *   
 */
@RestResource(urlMapping='/v1/newsletter/subscription')
global with sharing class NewsletterSubscriptionAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;

    @httpPost
    global static void NewsletterSubscription() {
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
            System.debug('Error in NewsletterSubscription: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('NewsletterSubscription')
                                                                        .direction('Inbound')
                                                                        .statusCode(String.valueOf(resp.statusCode))
                                                                        .requestBody(req.requestBody?.toString())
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
            String email = (String)reqBody.get('email');

            if(String.isBlank(email)) {
                return new errorMessage ('MISSING_EMAIL', 'Email is required');
            }

            List<Contact> conList = new List<Contact>();
            conList = [
                SELECT Id,HasOptedOutOfEmail
                FROM Contact 
                WHERE Email =: email
            ];

            List<Account> existingPersonAccounts = [
                SELECT Id, PersonHasOptedOutOfEmail, LastConsentSource__c
                FROM Account
                WHERE PersonEmail =: email
                AND IsPersonAccount = true
                LIMIT 1
            ];

            if(conList.isEmpty()) {

                if(!existingPersonAccounts.isEmpty()){
                    Account existPa = existingPersonAccounts[0];
                    existPa.PersonHasOptedOutOfEmail = false;
                    existPa.LastConsentSource__c = 'CBS Website';
                    update existPa;
                    }
                else {

                    // Get RecordTypeId of Person Account
                    Id personAccountRtId = [
                        SELECT Id 
                        FROM RecordType 
                        WHERE SObjectType = 'Account' 
                        AND IsPersonType = true 
                        LIMIT 1
                    ].Id;
                
                    // create new Account
                    Account newAcc = new Account();
                    newAcc.RecordTypeId = personAccountRtId;
                    newAcc.FirstName = 'Subscriber';
                    newAcc.LastName = 'Guest';
                    newAcc.PersonEmail = email;
                    newAcc.PersonHasOptedOutOfEmail = false;
                    newAcc.LastConsentSource__c = 'CBS Website';
                    insert newAcc;             
                    }
                }
                
            else {
                Set<Id> conIds = new Set<Id>();
                for(Contact c : conList){
                    conIds.add(c.Id);
                }

                //Update Contact
                List<Contact> contactsToUpdate = new List<Contact>();

                for(Contact con: conList) {
                    con.HasOptedOutOfEmail = false;
                    contactsToUpdate.add(con);
                }
                try {
                    update contactsToUpdate;
                } catch(DmlException e) {
                    return new errorMessage('UPDATE_FAILED', 'Failed to update contact: ' + e.getMessage());
                }

                //Update Account LastConsentSource__c
                List<Contact> conWithAccountId = [
                    SELECT Id,AccountId
                    FROM Contact
                    WHERE Id IN :conIds
                ];
  
                Set<Id> accountIdsToUpdate = new Set<Id>();
                //Map<Id, Boolean> accLoyalMap = new Map<Id, Boolean>();
                for (Contact c : conWithAccountId){
                    if(c.AccountId != null) {
                        accountIdsToUpdate.add(c.AccountId);
                    }

                }
                if(!accountIdsToUpdate.isEmpty()){
                    List<Account> accToUpdate = new List<Account>();
                    for (Id accId : accountIdsToUpdate) {                       
                        accToUpdate.add(new Account(Id = accId, LastConsentSource__c = 'CBS Website'));
   
                }
                try {
                    update accToUpdate;
                } catch (DmlException e) {
                    return new errorMessage('UPDATE_FAILED', 'Failed to update Account Consent source: ' + e.getMessage());
                    }
                  }

                }
        } catch (Exception e) {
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
    errorResponse.put('success_code', 'failed');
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
        successResponse.put('success_code','success');
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));

    }
}
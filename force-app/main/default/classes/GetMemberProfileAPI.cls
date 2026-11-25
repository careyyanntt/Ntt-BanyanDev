/** 
  * @description: get member profile
  * @parameter:
  *     accountId: member person account id
  * 
  * @response:
  *     success: member related fields
  *     error:  invalid account id
  *
  * @modification history:
  * Date         Author                         Description
  * -----------  -------------------            -----------------------------------------------
  * 20260428     NTT DATA                       init for WeChat Mini Program integration project
  * 20260624     DigitalAlchemy                 add new response fields: source, Stay_Interests__c,Destination_Types__c
  *
  * @usage: 
  * - WeChat Mini Program to display member profile in member center
  * 
  * @notes: 
  * - 
  */

@RestResource(urlMapping='/v1/member/profile')
global without sharing class GetMemberProfileAPI {
    
    private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;
    private static List<LoyaltyProgramMember> lstMember = null;
    private static List<User> lstUser = null;
    
    @HttpGet
    global static void queryMember() {
        ErrorMessage errMsg;
        try {
            res.addHeader('Content-Type', 'application/json');

            errMsg = processRequest();

            if (errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse();
            }
        }
        catch (Exception e) {
            errMsg = new ErrorMessage('exception', e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
                                                        .functionName('GetMemberProfile')
                                                        .direction('Inbound')
                                                        .statusCode(String.valueOf(res.statusCode))
                                                        .requestBody(String.valueOf(req.Params))
                                                        .responseBody(res.responseBody.toString())
                                                        .ErrorMessage(errMsg?.msg)
                                                        .build();
        insert log;
    }

    private static ErrorMessage processRequest() {
        try {
            String accountId = req.params.get('accountId');

            if (String.isBlank(accountId)) {
                return new ErrorMessage('required_parameter_missing', 'accountId is required.');
            }

            query(accountId);
            
            if (lstMember == null || lstMember.size() == 0) {
                return new ErrorMessage('no_member_found', 'No member found.');
            }
        }
        catch (Exception e) {
            return new ErrorMessage('exception', e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    private static void query(String accountId) {
        lstMember = [SELECT Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            Contact.Account.IsPersonAccount,
                            Contact.AccountId,
                            Contact.Account.FirstName, 
                            Contact.Account.LastName,
                            Contact.Account.AlternativeFirstName__c,
                            Contact.Account.AlternativeLastName__c,
                            Contact.Account.AlternateName__c,
                            Contact.Account.PersonTitle, 
                            Contact.Account.Gender__pc, 
                            Contact.Account.Birthdate__pc,
                            Contact.Account.PreferredName__pc,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.Country__c,
                            Contact.Account.State_Province_Code__c,
                            Contact.Account.City__c,
                            Contact.Account.Zip_Code__c,
                            Contact.Account.Address_1__c,
                            Contact.Account.Address_2__c,
                            Contact.Account.Spend_Amount__c,
                            Contact.Account.Number_of_Stays__c,
                            Contact.Account.Stay_Interests__c,
                            Contact.Account.Destination_Types__c,
                            Contact.Account.LastConsentSource__c,
                            Contact.HasOptedOutOfEmail
                    FROM LoyaltyProgramMember 
                    WHERE Contact.AccountId =: accountId];

        lstUser = new List<User>();
        lstUser = [SELECT Username, IsDummyEmail__c FROM User WHERE AccountId =: accountId];
    }

    public class ErrorMessage {
        public String code {get;set;}
        public String msg {get;set;}
        public ErrorMessage (String code, String msg) {
            this.code = code;
            this.msg = msg;
        }
    }

    private static void buildErrorResponse(ErrorMessage errMsg) {
        res.statusCode = 400;

        Map<String, Object> errorResponse = new Map<String, Object>();
        errorResponse.put('status', 'failed');
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        res.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse() {
        res.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('source', 'MemberPortal');
        successResponse.put('accountId', lstMember[0].Contact.AccountId);
        Map<String, Object> member = new Map<String, Object>();
        member.put('MembershipNumber', lstMember[0].MembershipNumber);
        member.put('MemberStatus', lstMember[0].MemberStatus);
        member.put('EnrollmentDate', lstMember[0].EnrollmentDate);
        member.put('FirstName', lstMember[0].Contact.Account.FirstName);
        member.put('LastName', lstMember[0].Contact.Account.LastName);
        member.put('AlternativeFirstName__c', lstMember[0].Contact.Account.AlternativeFirstName__c);
        member.put('AlternativeLastName__c', lstMember[0].Contact.Account.AlternativeLastName__c);
        member.put('AlternateName__c', lstMember[0].Contact.Account.AlternateName__c);
        member.put('Title', lstMember[0].Contact.Account.PersonTitle);
        member.put('Gender__pc', lstMember[0].Contact.Account.Gender__pc);
        member.put('Birthdate__pc', lstMember[0].Contact.Account.Birthdate__pc);
        member.put('PreferredName__pc', lstMember[0].Contact.Account.PreferredName__pc);
        member.put('Email', lstMember[0].Contact.Account.PersonEmail);
        member.put('PersonMobilePhone', lstMember[0].Contact.Account.PersonMobilePhone);
        member.put('Country__c', lstMember[0].Contact.Account.Country__c);
        member.put('State_Province_Code__c', lstMember[0].Contact.Account.State_Province_Code__c);
        member.put('City__c', lstMember[0].Contact.Account.City__c);
        member.put('Zip_Code__c', lstMember[0].Contact.Account.Zip_Code__c);
        member.put('Address_1__c', lstMember[0].Contact.Account.Address_1__c);
        member.put('Address_2__c', lstMember[0].Contact.Account.Address_2__c);
        member.put('Spend_Amount__c', lstMember[0].Contact.Account.Spend_Amount__c);
        member.put('Number_of_Stays__c', lstMember[0].Contact.Account.Number_of_Stays__c);
        member.put('Stay_Interests__c', lstMember[0].Contact.Account.Stay_Interests__c);
        member.put('Destination_Types__c',lstMember[0].Contact.Account.Destination_Types__c);
        member.put('LastConsentSource__c',lstMember[0].Contact.Account.LastConsentSource__c);
        member.put('HasOptedOutOfEmail',lstMember[0].Contact.HasOptedOutOfEmail);
        if (lstUser != null && lstUser.size() == 1) {
            member.put('Username', lstUser[0].Username);
            member.put('IsDummyEmail__c', lstUser[0].IsDummyEmail__c);
        }
        successResponse.put('member', member);
        res.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }
}
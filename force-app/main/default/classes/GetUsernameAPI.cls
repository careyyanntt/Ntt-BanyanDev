/** 
  * @description: query member and member user by email or phone
  * @parameter:
  *     verificationmethod: 'email' or 'phone'
  *     value: email or phone (format should follow international standard, ex +86138xxxxxx) value
  * 
  * @response: based on the response, the client will process different scenario
  *     if Username found: the member exists and can't register new member, go to login process
  *     if Username not found:
  *             if member id exits and member status is pending activation: go to activate member process
  *             else: go to register new member process
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260428     NTT DATA                       init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - WeChat Mini Program to login / register new member / activate member
  * 
  * @notes: 
  * - 
  */

@RestResource(urlMapping='/v1/member/username')
global without sharing class GetUsernameAPI {
    
    private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;
    private static User user = null;
    private static LoyaltyProgramMember member = null;
    
    @HttpGet
    global static void query() {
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
                                                        .functionName('QueryUserByEmailOrMobile')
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
            String verificationmethod = req.params.get('verificationmethod');
            String value = req.params.get('value');

            if (String.isBlank(verificationmethod) || String.isBlank(value)) {
                return new ErrorMessage('required_parameter_missing', 'verificationmethod and value parameters are required.');
            }
            
            if (verificationmethod != 'email' && verificationmethod != 'phone') {
                return new ErrorMessage('invalid_verification_method', 'Only email or phone verification method are supported.');
            }

            List<User> lstUser = queryUser(verificationmethod, value);
            if (lstUser != null && lstUser.size() != 0) {
                user = lstUser[0];
            }
            
            List<LoyaltyProgramMember> lstMember = queryMember(verificationmethod, value);
            if (lstMember != null && lstMember.size() != 0) {
                member = lstMember[0];
            }
        }
        catch (Exception e) {
            return new ErrorMessage('exception', e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    private static List<User> queryUser(String verificationmethod, String value) {
        List<User> users = null;
        if (verificationmethod == 'email') {
            users = UserUtils.memberEmailDupeCheck(value);
        } else if (verificationmethod == 'phone') {
            users =  UserUtils.memberMobilePhoneDupeCheck(value);
        }

        return users;
    }

    private static List<LoyaltyProgramMember> queryMember(String verificationmethod, String value) {
        List<LoyaltyProgramMember> members = null;
        if (verificationmethod == 'email') {
            members = LoyaltyMembershipSelector.selectMemberByEmail(value);
        } else if (verificationmethod == 'phone') {
            members =  LoyaltyMembershipSelector.selectMemberByPhone(value);
        }

        return members;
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
        Map<String, Object> data = new Map<String, Object>();
        data.put('Username', user?.Username);
        data.put('AccountId', member?.Contact.AccountId);
        data.put('AlternativeFirstName__c', member?.Contact.Account.AlternativeFirstName__c);
        data.put('AlternativeLastName__c', member?.Contact.Account.AlternativeLastName__c);
        data.put('FirstName', member?.Contact.Account.FirstName);
        data.put('LastName', member?.Contact.Account.LastName);
        data.put('MembershipNumber', member?.MembershipNumber);
        data.put('MemberStatus', member?.MemberStatus);
        successResponse.put('data', data);
        res.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }
}
/**
 * Description: Pre-Registration for New Member Creation
 * 
 * Parameter:
 *   firstName(Required),lastName(Required)
 *   email,phone(One of email and phone can be optional, while the other should be mandatory)
 *   sfProperty,sfSource
 * 
 * Response:
 *     success: status_code and status 
 *     error:   error code and error message
 *
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-07-02:  DigitalAlchemy                  init version 
 *   
 *   
 */
@RestResource(urlMapping='/v1/member/pre-registration')
global with sharing class MemberPreRegistrationAPI {
        private static RestRequest req = RestContext.request;
        private static RestResponse resp = RestContext.response;
        private static String toggleExecutionLog = '';

        private class ValidationResult {
            public errorMessage err {get;set;}
            public LoyaltyProgramMember pendingMember {get;set;}
        }

    @HttpPost 
    global static void MemberPreRegister() {
        errorMessage errMsg;
        try {
            resp.addHeader('Content-Type', 'application/json');
            Map<String, Object> response = new Map<String, Object>();
            //errMsg = processRequest(response);

            Map<String, Object> reqBody = (Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString());
            String firstName = (String) reqBody.get('firstName');
            String lastName = (String) reqBody.get('lastName');
            String email = (String) reqBody.get('email');
            String phone = (String) reqBody.get('phone');
            String sfProperty = (String) reqBody.get('sfProperty');
            String sfSource = (String) reqBody.get('sfSource');

            if(String.isBlank(firstName) || String.isBlank(lastName)) {
                errMsg = new errorMessage('MISSING_REQUIRED_PARAMETER', 'firstName and lastName should be required');
                buildErrorResponse(errMsg);
                return;
            }

            if(String.isBlank(email) && String.isBlank(phone)) {
                errMsg = new errorMessage('MISSING_EMAIL_OR_PHONE', 'Either email or phone must be provided');
                buildErrorResponse(errMsg);
                return;
            }

            ValidationResult validResult = processValidation(email,phone);
            if(validResult.err != null) {
                if('PENDING_ACTIVATION'.equals(validResult.err.code) && validResult.pendingMember != null) {
                    try{
                        toggleMemberStatus(validResult.pendingMember);
                        toggleExecutionLog = 'toggleMemberStatus executed successfully, LPM Id:' + validResult.pendingMember.Id;
                    }catch(Exception ex){
                        toggleExecutionLog = 'toggleMemberStatus exception occurred: ' + ex.getMessage() + ' | Stack:' + ex.getStackTraceString();
                        System.debug(toggleExecutionLog);
                    }
                }
                errMsg = validResult.err;
                buildErrorResponse(errMsg);
                return;
            }

            errMsg = processRequest(response, firstName,lastName,email,phone,sfProperty,sfSource);
            if(errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(response);
            }

    } catch (Exception e) {
        System.debug('Error in MemberPreRegister: ' + e.getMessage());
        errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        buildErrorResponse(errMsg);
        
    }finally {
        String finalLogMsg = errMsg?.msg;
        if(!String.isBlank(toggleExecutionLog)){
            if(String.isBlank(finalLogMsg)){
                finalLogMsg = toggleExecutionLog;
            }else{
                finalLogMsg = finalLogMsg + ' || ToggleLog:' + toggleExecutionLog;
            }
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('MemberPreRegister')
                                                                    .direction('Inbound')
                                                                    .statusCode(String.valueOf(resp.statusCode))
                                                                    .requestBody(req.requestBody.toString())
                                                                    .responseBody(resp.responseBody.toString())
                                                                    .errorMessage(errMsg?.msg)
                                                                    .build();
        insert log;

        }
    }

    private static errorMessage processRequest(Map<String, Object> response,
                                                String firstName,
                                                String lastName,
                                                String email,
                                                String phone,
                                                String sfProperty,
                                                String sfSource) {
        try {
            //check if Account exist by Email or by combination of Phone,FirstName,LastName
            Account matchedAcc = null;
            if(!String.isBlank(email)){
                List<Account> accList = findPersonAccountsByEmail(email);
                if(!accList.isEmpty()){
                    matchedAcc = accList[0];
                }
            }
            else if (!String.isBlank(phone)) {
                List<Account> accList = findPersonAccountsByNameAndPhone(firstName,lastName,phone);
                if(!accList.isEmpty()){
                    matchedAcc = accList[0];
                }
            }

            Account accountToProcess;
            if (matchedAcc !=null) {
                //accountToProcess = matchedAcc;
                accountToProcess = [
                SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone,RecordTypeId,Number_of_Stays__c,Stay_Count__c,Spend_Amount__c,Original_Email__c,Description
                FROM Account
                WHERE Id =: matchedAcc.Id
                ];
            }
            else {
                //New Account
                accountToProcess = new Account(      
                                                FirstName = firstName,
                                                LastName = lastName,
                                                PersonEmail = email,
                                                PersonMobilePhone = phone,
                                                RecordTypeId=Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
                                                Number_of_Stays__c = 0,
                                                Stay_Count__c = 0, 
                                                Spend_Amount__c = 0,
                                                Description = ''
                                            );
            }



            LoyaltyProgramMember memberRecord;
            memberRecord = EnrollmentUtils.processMemberEnrollment(accountToProcess, 'Online Booking Journey', sfProperty, null);
            
            if (memberRecord == null) {
               return new errorMessage('NO_MEMBER','Member record is null; skipping contact assignment and tier update.');
                }
            
            memberRecord = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(memberRecord.Id);

            if(memberRecord.ContactId == null){
                return new errorMessage('NO_CONTACT','Member record or ContactId is null after enrollment.');
            }
                
            //Update Member Tier ExpirationDate
            List<LoyaltyMemberTier> memberTiers = [SELECT Id, TierExpirationDate From LoyaltyMemberTier WHERE LoyaltyMemberId =:memberRecord.Id ];
            if(!memberTiers.isEmpty()){
                Date endOfThisYear = Date.newInstance(System.today().year()+1, 1,1).addDays(-1);
                memberTiers.get(0).TierExpirationDate = endOfThisYear;
                update memberTiers;
            }
                     
        } catch (Exception e) {
                return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
             }
        return null;

    } 

    private static ValidationResult processValidation(String email,String phone) {
        ValidationResult result = new ValidationResult();
        List<LoyaltyProgramMember> memberList  = new list<LoyaltyProgramMember>();
        String identifierType;

        if(!String.isBlank(email)){
            memberList  = LoyaltyMembershipSelector.selectMemberByEmail(email);
            identifierType = 'email';
        }
        else if (!String.isBlank(phone)){
            memberList  = LoyaltyMembershipSelector.selectMemberByPhone(phone);
            identifierType = 'phone';
        }

        if(!memberList.isEmpty()){
            LoyaltyProgramMember member = memberList[0];
            String status = member.MemberStatus;
            String errorCode;
            String errorMsg;

            if(status == 'Active'){
                if(identifierType == 'email'){
                    errorCode = 'EMAIL_OCCUPIED';
                } else {
                    errorCode = 'PHONE_OCCUPIED';
                }
                errorMsg = 'The '+identifierType+' is already occupied by a member';
                result.err = new errorMessage(errorCode, errorMsg);
                return result;
            } 
            else if (status == 'Pending Activation') {
                errorCode = 'PENDING_ACTIVATION';
                errorMsg = 'A member already exists with the '+identifierType+', but it is pending activation.';
                result.err = new errorMessage(errorCode, errorMsg);
                result.pendingMember = member;
                return result;
            }
        } 
        else {
            if(!String.isBlank(email)) {
                //Blacklisted email domain -> EmailVerificationException
                if (AccountUtils.proxyAgencyEmailDomainCheck(email)) {
                    result.err = new errorMessage('EMAIL_BLACKLISTED','Please verify email address');
                    return result;
                    }
                }
            else if (!String.isBlank(phone)) {
                //Phone blacklist check
                if (AccountUtils.phoneBlackListCheck(phone)) {
                    result.err = new errorMessage('PHONE_BLACKLISTED','Please verify mobile number');
                    return result;
                }
                //Phone length check
                if (AccountUtils.phoneCharLengthCheck(phone)) {
                    result.err = new errorMessage('PHONE_LENGTH_INVALID','Invalid mobile number length.');
                    return result;
                }
            }   
        }
        return result;
    }


    private static List<Account> findPersonAccountsByEmail(String email){
        return [
            SELECT Id,Name,PersonEmail,PersonMobilePhone
            FROM Account
            WHERE PersonEmail =: email
            AND IsPersonAccount = true
            LIMIT 1
        ];
    }

    private static List<Account> findPersonAccountsByNameAndPhone(String firstName, String lastName, String phone){
        return [
            SELECT Id,Name,PersonEmail,PersonMobilePhone
            FROM Account
            WHERE FirstName = :firstName
            AND LastName = :lastName
            AND PersonMobilePhone = :phone
            AND IsPersonAccount = true
            LIMIT 1
        ];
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
        errorResponse.put('status', 'failure');
        errorResponse.put('error_msg',errMsg.msg);
        errorResponse.put('status_code', errMsg.code);
        resp.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> response){
        resp.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('status_code', 'registration_link_sent');
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));

    }

    // Toggles MemberStatus Pending Activation → Inactive → Pending Activation.
    // On the second update old_object.MemberStatus = 'Inactive', which flips the
    // JBSystemFlow state-change condition from false to true and re-fires the JB event.
    private static void toggleMemberStatus(LoyaltyProgramMember member) {
        member.MemberStatus = 'Inactive';
        DatabaseUtils.SObjectDmlResults toInactive = DatabaseUtils.updateSObjects(new List<LoyaltyProgramMember>{ member }, false);
        if (!toInactive.mapSObjectsFailureWithErrors.isEmpty()) {
            System.debug('UPDATE_LPM_STATUS_FAILED: Failed to update member status to Inactive');
            return;
        } 
        member.MemberStatus = 'Pending Activation';
        DatabaseUtils.SObjectDmlResults toPending = DatabaseUtils.updateSObjects(new List<LoyaltyProgramMember>{ member }, false);
        if (!toPending.mapSObjectsFailureWithErrors.isEmpty()) {
            System.debug('UPDATE_LPM_STATUS_FAILED: Failed to restore member status to Pending Activation');
            return;
        }
    }
}
/**
 * Description:
 * A RESTful Apex class that listens for enrollment requests at the '/v1/enrollment/*' endpoint.
 * This class processes incoming POST requests to enroll guests into a loyalty program based on their PMS (Property Management System) information.
 * Supports two enrolment paths driven by the EnrolMethod field in the payload:
 *
 * Mobile Enrolment (EnrolMethod = 'Mobile'):
 * - Performs precondition checks on mobile number: null/blank, blacklist, length, and duplicate member check.
 * - Queries GuestPMSId__c records filtered by PersonMobilePhone.
 * - Creates stub Account with PersonMobilePhone when no PMS match is found.
 * - Returns mobile number in the success response.
 *
 * Email Enrolment (default, EnrolMethod absent or not 'Mobile'):
 * - Performs precondition checks on email: null/blank, blacklisted domain, and duplicate member check.
 * - Queries GuestPMSId__c records filtered by PersonEmail.
 * - Creates stub Account with PersonEmail when no PMS match is found.
 * - Returns email in the success response.
 *
 * For all enrolments, GuestPMSId__c lookups use RegisteredHotelId (the hotel where PMS first created
 * the guest profile) combined with GuestPMSId as the lookup key. Falls back to HotelId when
 * RegisteredHotelId is absent.
 *
 * Notes:
 * - Uses AccountUtils for mobile/email validations.
 * - HotelId is the hotel where enrolment was initiated; RegisteredHotelId is where the PMS profile was first created.
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-03-31: DigitalAlchemy
 *   Updated to add Email validations.
 * - 2026-06-29: DigitalAlchemy
 *   Added mobile enrolment path (EnrolMethod=Mobile), RegisteredHotelId-based PMS key lookup,
 *   and new payload fields (Mobile, EnrolSource, EnrolledByPmsUser, EnrolMethod, RegisteredHotelId).
 * - 2026-06-30: DigitalAlchemy
 *   Wired EnrolSource, RegisteredHotelId, EnrolledByPmsUser, and EnrolMethod through to LPM fields
 *   (RegisterSource__c, PMS_Registered_Hotel_ID__c, Enrolled_By_PMS_User__c, PMS_Enrol_Method__c)
 *   via the new 8-arg EnrollmentUtils.processMemberEnrollment overload.
 */
@RestResource(urlMapping='/v1/enrollment/*')
global with sharing class EnrollmentListener {
    private static final String GUEST_PMS_ID_KEY_SUFFIX = '_GST';
    private static final String ENROL_METHOD_MOBILE     = 'Mobile';

    @httpPost
    global static Response enrollGuest(){
        RestRequest req = RestContext.request;
        RestResponse res = Restcontext.response;
        Response resp = new Response();

        try{
            // Deserialize incoming request payload
            String reqBodytxt = RestContext.Request.requestBody.toString();
            APIRequest request = (APIRequest)JSON.deserialize(reqBodytxt, APIRequest.class);

            // Determine enrolment path: Mobile or Email
            Boolean isMobileEnrolment = ENROL_METHOD_MOBILE.equalsIgnoreCase(request.customer.enrolMethod);

            if (isMobileEnrolment) {
                // Mobile path preconditions
                // 1) Null/blank check on mobile, firstName, lastName
                if (String.isBlank(request.customer.mobile) || String.isBlank(request.customer.firstName) || String.isBlank(request.customer.lastName)) {
                    throw new AccountUtils.NoContactInformationException('Please update mobile number/contact information before enrolling guest again.');
                }
                // 2) Phone blacklist check
                if (AccountUtils.phoneBlackListCheck(request.customer.mobile)) {
                    throw new AccountUtils.EmailVerificationException('Please verify mobile number');
                }
                // 3) Phone length check
                if (AccountUtils.phoneCharLengthCheck(request.customer.mobile)) {
                    throw new AccountUtils.MissingKeyDetailsException('Invalid mobile number length.');
                }
                // 4) Duplicate mobile check via LoyaltyProgramMemberContact subquery
                List<Contact> existingContacts = AccountSelector.selectMemberByPhone(request.customer.mobile);
                for (Contact c : existingContacts) {
                    if (!c.LoyaltyProgramMemberContact.isEmpty()) {
                        throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: ' + c.LoyaltyProgramMemberContact[0].MembershipNumber);
                    }
                }
            } else {
                // Email path preconditions (original logic)
                // 1) Null/blank check
                if (AccountUtils.customerEmailNullCheck(request.customer.email, request.customer.firstName, request.customer.lastName)) {
                    // throw new AccountUtils.MissingKeyDetailsException('Missing key details in member\'s profile.');
                    throw new AccountUtils.NoContactInformationException('Please update email address/contact number before enrolling guest again.');
                }
                // 2) Blacklist domain check
                if (AccountUtils.proxyAgencyEmailDomainCheck(request.customer.email)) {
                    throw new AccountUtils.EmailVerificationException('Please verify email address');
                }
                // 3) Duplicate email check
                RegistrationAccountService accountService = new RegistrationAccountService();
                LoyaltyProgramMember existMember = accountService.getExistingMemberByMemberEmail(request.customer.email);
                if(existMember != null){
                    throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
                }else{
                    List<User> duplicateUsers = UserUtils.memberEmailDupeCheck(request.customer.email);
                    if (!duplicateUsers.isEmpty()) {
                        // throw new AccountUtils.DuplicateEmailException('Email already exist');
                        existMember = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(duplicateUsers.get(0).AccountId);
                        throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
                    }
                }
            }

            // Build possiblePMSIds using registeredHotelId (the hotel where PMS first created the guest profile).
            // Falls back to hotelId when registeredHotelId is absent.
            Set<String> possiblePMSIds = new Set<String>();
            String registeredBase = (String.isNotBlank(request.customer.registeredHotelId)
                ? request.customer.registeredHotelId
                : request.customer.hotelId) + '_' + request.customer.guestPMSID;
            possiblePMSIds.add(registeredBase);
            possiblePMSIds.add(registeredBase + GUEST_PMS_ID_KEY_SUFFIX);

            // Query GuestPMSIds filtered by personal details to ensure correct guest matching
            List<GuestPMSId__c> pmsIds;
            if (isMobileEnrolment) {
                pmsIds = AccountSelector.selectGuestPMSIdsByPhone(possiblePMSIds, request.customer.mobile, request.customer.firstName, request.customer.lastName);
            } else {
                pmsIds = AccountSelector.selectGuestPMSIds(possiblePMSIds, request.customer.email, request.customer.firstName, request.customer.lastName);
            }

            Account accountToProcess = new Account();
            if(!pmsIds.isEmpty()){
                Set<Id> accountIdSet = new Set<Id>();
                for(GuestPMSId__c guestPMSId : pmsIds){
                    accountIdSet.add(guestPMSId.Account__c);
                }

                if(!accountIdSet.isEmpty()){
                    List<LoyaltyProgramMember> memberList = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(accountIdSet);
                    if(!memberList.isEmpty()) throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+memberList.get(0).MembershipNumber);
                }

                // If there is no withBanyan Membership linked, use the existing PersonAccount for enrollment to link the new membership instead of creating a new account.
                accountToProcess = AccountSelector.selectAccountById(pmsIds.get(0).Account__c);
            }else{
                // No PMS match found; create a stub Account for enrollment
                if (isMobileEnrolment) {
                    accountToProcess = new Account(
                        FirstName = request.customer.firstName,
                        LastName = request.customer.lastName,
                        PersonMobilePhone = request.customer.mobile,
                        RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId()
                    );
                } else {
                    accountToProcess = new Account(
                        FirstName = request.customer.firstName,
                        LastName = request.customer.lastName,
                        PersonEmail = request.customer.email,
                        RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId()
                    );
                }
            }

            // Proceed with enrollment — pass enrolSource from payload so LPM.RegisterSource__c stores the actual source.
            // Falls back to 'PMS' if enrolSource is absent. Also stores registeredHotelId, enrolledByPmsUser, enrolMethod on LPM.
            String enrolSourceVal = String.isNotBlank(request.customer.enrolSource) ? request.customer.enrolSource : 'PMS';
            LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
                accountToProcess,
                enrolSourceVal,
                request.customer.hotelId,
                request.customer.guestPMSID,
                reqBodytxt,
                request.customer.registeredHotelId,
                request.customer.enrolledByPmsUser,
                request.customer.enrolMethod
            );

            LoyaltyProgramMember dbMember = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(member.Id);
            System.debug('dbMember :'+dbMember);

            if (isMobileEnrolment) {
                resp = handleSuccess(res, member.Id, dbMember.MembershipNumber, null, request.customer.mobile);
            } else {
                resp = handleSuccess(res, member.Id, dbMember.MembershipNumber, dbMember.Contact.Email, null);
            }
        }catch(AccountUtils.NoContactInformationException ex){
            resp = handleError(res,502,ex.getMessage());
        }catch(AccountUtils.FoundExistMemberException ex){
            resp = handleError(res,503,ex.getMessage());
        }catch(AccountUtils.DuplicateEmailException ex){
            resp = handleError(res,506,ex.getMessage());
        }catch(AccountUtils.EmailVerificationException ex){
            resp = handleError(res,505,ex.getMessage());
        }catch(AccountUtils.MissingKeyDetailsException ex){
            resp = handleError(res,504,ex.getMessage());
        }catch(Exception ex){
            resp = handleError(res,ex);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('POST-Enrollment')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.ValueOf(res.statusCode))
                                                                                .requestBody(RestContext.Request.requestBody.toString())
                                                                                .responseBody(JSON.serialize(resp))
                                                                                .errorMessage(String.join(resp.errors, ',\n'))
                                                                                .errorStackTrace(resp.stackTrace)
                                                                                .build();
        insert log;
        return resp;
    }

    @TestVisible
    private static Response handleSuccess(RestResponse res,Id memberId, String memberNumber,String emailAdd){
        Response resp = new Response();
        res.statusCode = 200;
        resp.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        resp.id = memberId;
        resp.loyaltyMemberId = memberNumber;
        resp.email = emailAdd;
        resp.success = true;
        resp.errors = new List<String>();
        return resp;
    }
    @TestVisible
    private static Response handleSuccess(RestResponse res, Id memberId, String memberNumber, String emailAdd, String mobileNum){
        Response resp = new Response();
        res.statusCode = 200;
        resp.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        resp.id = memberId;
        resp.loyaltyMemberId = memberNumber;
        resp.email = emailAdd;
        resp.mobile = mobileNum;
        resp.success = true;
        resp.errors = new List<String>();
        return resp;
    }
    @TestVisible
    private static Response handleSuccessMock(){

        Response resp = new Response();
        resp.id = SObjectUtil.getMockUpSObjectId('Account', '0001');
        resp.loyaltyMemberId = 'MOCK000001';
        resp.success = true; 
        resp.email = 'some.email@gmail.com';
        resp.errors = new List<String>();
        return resp;
    }
    
    @TestVisible
    private static Response handleError(RestResponse res,Exception ex){
        Response resp = new Response();
        res.statusCode = 500;
        resp.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');
        System.debug('ERROR -> '+ex.getStackTraceString());
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();

        return resp;
    }
    @TestVisible
    private static Response handleError(RestResponse res,Integer statusCode, String message){
        Response resp = new Response();
        res.statusCode = 500;
        resp.statusCode = statusCode;
        res.addHeader('Content-Type', 'application/json');

        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{message};
        return resp;
    }
    @TestVisible
    private static Response handleError(RestResponse res,String message){
        Response resp = new Response();
        res.statusCode = 500;
        resp.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');

        
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{message};
        return resp;
    }

    global class APIRequest{
        global String   type;
        global PMSGuest  customer;
    }
    global class PMSGuest{
        global String guestPMSID;
        global String hotelId;           // Hotel where enrolment is initiated
        global String email;             // Optional for mobile enrolment
        global String firstName;
        global String lastName;
        global String mobile;            // Mandatory for mobile enrolment (EnrolMethod = 'Mobile')
        global String enrolSource;       // e.g. 'PMS - China' or 'PMS'
        global String enrolledByPmsUser; // PMS user who triggered the enrolment
        global String enrolMethod;       // 'Mobile' routes to mobile path; absent/other uses email path
        global String registeredHotelId; // Hotel where PMS first created the guest profile; used as PMS key prefix
    }

    global class Response{
        global Id id;
        global String   loyaltyMemberId;
        global Boolean  success;
        global Integer  statusCode;
        global String   email;
        global String   mobile;   // populated for mobile enrolments
        global List<String> errors;
        private String stackTrace;
    }
}
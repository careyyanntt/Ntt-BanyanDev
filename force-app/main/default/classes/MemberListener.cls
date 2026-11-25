/**
 * REST listener for member (Account) profile updates via PATCH.
 * Centralises inbound PATCH /v1/member/* handling: payload parsing,
 * business-rule enforcement (no email/phone edits, mobile-phone dedup),
 * Account update, HasOptedOutOfEmail propagation to the linked Contact,
 * and IntegrationLog__c capture for every call.
 *
 * This service can be called by:
 * - WeChat Mini Program (member profile update)
 * - Any external system hitting /services/apexrest/v1/member/*
 *
 * Key Features:
 * - PATCH /v1/member/* — updates member Account fields by customerId
 * - Blocks email and mobile-phone field changes (must go through dedicated flows)
 * - Deduplicates mobile phone across loyalty members before accepting an update
 * - Propagates HasOptedOutOfEmail to the linked Contact record when provided
 * - Writes IntegrationLog__c for every request regardless of outcome
 *
 * @group Listeners
 * @see IntegrationLogService
 * @see LoyaltyMembershipSelector
 *
 * History:
 * 2026-07-01: DigitalAlchemy
 * CR — Added mobile-phone duplicate check, blocked email & phone update,
 * added HasOptedOutOfEmail propagation to linked Contact.
 *
 * 2026-07-03: DigitalAlchemy
 * Added file-level JSDoc, section dividers, and inline method comments.
 *
 * 2026-07-07: DigitalAlchemy                 
 * update logic to forbid update if original email/phone exists, allow update only when original is empty
 * 
 * 2026-07-07: DigitalAlchemy  
 * add logic to update LastConsentSource__c for a logged-in member - Marketing Updates and Promotions.
 * 
 * 2026-10-23: James Jiang  
 * update HasOptedOutOfEmail and LastConsentSource__c logic
 */
@RestResource(urlMapping='/v1/member/*')
global class MemberListener {

    // ─── Public API ──────────────────────────────────────────────────────────

    // Accepts a PATCH payload, enforces update rules, persists changes, and logs every call.
    @httpPatch
    global static Response updateMember(){
        RestRequest req = RestContext.request;
        RestResponse res = Restcontext.response;
        Response resp = new Response();

        try{
            String reqBodytxt = RestContext.Request.requestBody.toString();

            Map<String, Object> jsonMap = (Map<String, Object>)JSON.deserializeUntyped(reqBodytxt);
            Boolean hasMemberPhoneKey = false;
            Boolean hasMemberEmailKey = false;
            Boolean hasHasOptedOutOfEmailKey = false;

            Map<String, Object> memberMap = new Map<String, Object>();
            if(jsonMap.containsKey('member')){
                memberMap = (Map<String, Object>)jsonMap.get('member');
                hasMemberPhoneKey = memberMap.containsKey('PersonMobilePhone');
                hasMemberEmailKey = memberMap.containsKey('PersonEmail');
                hasHasOptedOutOfEmailKey = memberMap.containsKey('HasOptedOutOfEmail') && memberMap.get('HasOptedOutOfEmail') != null;
            }

            MemberRequest requestBody = (MemberRequest)JSON.deserialize(reqBodytxt, MemberRequest.class);

            List<Account> oldAccList = [
                SELECT PersonEmail, PersonMobilePhone 
                FROM Account 
                WHERE Id = :requestBody.customerId
                LIMIT 1
            ];

            if(oldAccList.isEmpty()){
                resp = handleError(res, 'The provided customerId does not exist in Account.');
                return resp;
            }

            Account oldAcc = oldAccList[0];

            Boolean oldhasPhone = String.isNotBlank(oldAcc.PersonMobilePhone);
            Boolean oldhasEmail = String.isNotBlank(oldAcc.PersonEmail);

            // add member mobile phone duplicate check for WeChat Mini Program Integration project by NTT DATA, 20260612
            Boolean duplicateMobilePhone = false;
            if (String.isNotBlank(requestBody.member.PersonMobilePhone)) {
                LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(requestBody.customerId);
                // ideally this api should be used for member update only, but just in case used to update person account
                if (member != null && member.Id != null) {
                    List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByPhone(requestBody.member.PersonMobilePhone);
                    if (members != null && members.size() != 0) {
                        duplicateMobilePhone = true;
                    }
                }

            }

            if (duplicateMobilePhone) {
                resp = handleError(res, 'The Mobile Phone already exists.');
            }
            else {
                //DA add to not allow email & phone update once email/phone already set
                if((oldHasPhone && hasMemberPhoneKey) || (oldhasEmail && hasMemberEmailKey)) {
                resp = handleError(res, 'Mobile Phone and Email cannot be modified once already set.');
                return resp;
                }
                else {
                    requestBody.member.Id = requestBody.customerId;

                    // set default value
                    if (hasHasOptedOutOfEmailKey && String.isBlank(requestBody.member.LastConsentSource__c)) {
                        requestBody.member.LastConsentSource__c = 'Member Portal';
                    }
                    update requestBody.member;

                    //DA add to update Contact.HasOptedOutOfEmail
                    if(hasHasOptedOutOfEmailKey) {
                        List<Contact> conList = [
                            SELECT Id, HasOptedOutOfEmail
                            FROM Contact
                            WHERE AccountId =: requestBody.customerId
                        ];

                        if(!conList.isEmpty()){
                            for(Contact con: conList) {
                                con.HasOptedOutOfEmail = Boolean.valueOf(memberMap.get('HasOptedOutOfEmail'));
                            }
                            update conList;
                        }
                    }

                    resp = handleSuccess(res, requestBody.customerId);
                }


            }
        }catch(Exception ex){
            resp = handleError(res,ex);
        }

        // Always written outside try-catch so every call (success and failure) is captured
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('PATCH-Account')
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

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Stamps HTTP 200 and returns a success response carrying the updated record Id.
    @TestVisible
    private static Response handleSuccess(RestResponse res,Id customerId){
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = customerId;
        resp.success = true;
        resp.errors = new List<String>();
        return resp;
    }

    // Stamps HTTP 500 and returns a failure response from an uncaught exception (includes stack trace for log capture).
    @TestVisible
    private static Response handleError(RestResponse res,Exception ex){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');
        System.debug('ERROR -> '+ex.getStackTraceString());
        Response resp = new Response();
        resp.id = null;
        resp.success = false;
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();

        return resp;
    }

    // Stamps HTTP 500 and returns a failure response from a known business-rule violation (no stack trace).
    @TestVisible
    private static Response handleError(RestResponse res,String message){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = null;
        resp.success = false;
        resp.errors = new List<String>{message};

        return resp;
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /** Inbound PATCH payload for a member profile update. */
    public class MemberRequest{
        /** Source system identifier (e.g. 'MemberPortal'). */
        public String source;
        /** 18-digit Salesforce Account Id of the member to update. */
        public Id customerId;
        /** Partial Account record containing only the fields to update. */
        public Account member;
    }

    /** Standard response envelope returned by every endpoint on this listener. */
    global class Response{
        /** Id of the affected record; null on failure. */
        global Id id;
        /** True on HTTP 200, false on any error. */
        global Boolean success;
        /** Human-readable error messages; empty on success. */
        global List<String> errors;
        /** Stack trace captured on exception; private so it is excluded from the JSON response body. */
        private String stackTrace;
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    global class MemberListenerException extends Exception {}
}
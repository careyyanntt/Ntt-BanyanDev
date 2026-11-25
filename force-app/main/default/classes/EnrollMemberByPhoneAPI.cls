/** 
  * @description: member registration / activation by mobile phone
  * @parameter:
  * @request:
  *     FirstName: first name (pinyin)
  *     LastName: last name (pinyin)
  *     MobilePhone: mobile phone (ex +86138xxxxxx)
  *     UnionId: WeChat UnionId
  *     AlternativeFirstName: fist name (local)
  *     AlternativeLastName: last name (local)
  *     AlternateName: full name (local)
  *     Source: register source (ex PMS, WeChat Mini Program)
  *     Hotel: register hotel id (ex BTSGMR)
  *     MembershipNumber: if PMS Enroll  / Data Init Enroll already, send MembershipNumber as part of activation
  *
  * @response:
  *     success: Username
  *              AccountId, for query member profile API request
  *     error:  
  *
  *
  * @modification history:
  * Date         Author                         Description
  * -----------  -------------------            -----------------------------------------------
  * 20260428     NTT DATA                       init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - WeChat Mini Program to register new member, or activate member.
  *   Notes: 
  *     WeChat Mini Program should first call GetUsernameAPI to identify what process to follow: login, registration or activation. Both registration and activation will go into this api.
  *
  * @notes:
  * -
  *
  * History:
  * 2026-07-31: DigitalAlchemy
  * updateTier: added a guard to skip the TierExpirationDate overwrite when the member's
  * current tier carries the VISA status-match ReasonForChange
  * (LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH) — otherwise this method silently
  * clobbered the +1-year date already set by
  * LoyaltyMemberTierTriggerHandler.stampVisaStatusMatchTierExpiration. Also switched the
  * raw DML to DatabaseUtils.updateSObjects per house convention.
  *
  */

@RestResource(urlMapping='/v1/member/enroll')
global without sharing class EnrollMemberByPhoneAPI {
    
    private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;
    private static MemberInfo memberInfo = new MemberInfo();
    
    @HttpPost
    global static void enrollMember() {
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
                                                        .functionName('EnrollMemberByPhone')
                                                        .direction('Inbound')
                                                        .statusCode(String.valueOf(res.statusCode))
                                                        .requestBody(req.requestBody.toString())
                                                        .responseBody(res.responseBody.toString())
                                                        .ErrorMessage(errMsg?.msg)
                                                        .build();
        insert log;
    }

    private static ErrorMessage processRequest() {
        Savepoint sp = Database.setSavePoint();
        try {
            MemberEnrollmentRequest request = (MemberEnrollmentRequest)JSON.deserialize(req.requestBody.toString(), MemberEnrollmentRequest.class);
            memberInfo.request = request;
            
            // data validation and transformation
            validateAndTransform();

            // activation or registration
            LoyaltyProgramMember loyaltyMember = null;
            if (isActivation()) {
                loyaltyMember = activateMember();
            } else {
                loyaltyMember = createMember();
            }
            
            // create member user
            createUser();
        
            memberInfo.memberDetail = loyaltyMember;
        }
        catch (RegistrationValidationException e) {
            Database.rollback(sp);
            return new ErrorMessage('failed', e.getMessage()); 
        }
        catch (Exception e) {
            Database.rollback(sp);
            return new ErrorMessage('exception', e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    private static Boolean isActivation() {
        return String.isNotBlank(memberInfo.request.MembershipNumber);
    }

    private static LoyaltyProgramMember activateMember() {
        LoyaltyProgramMember member = verifyMember(memberInfo.request.MembershipNumber);

        updateMember(member);

        // bypass legacy members as the tier as been settled as part of data migration
        if (member.RegisterSource__c != 'WeChat Mini Program') {
            updateTier(member);
        }

        return member;
    }

    private static LoyaltyProgramMember verifyMember(String MembershipNumber) {
        List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByMemberId(MembershipNumber);
        if (members == null || members.size() == 0) {
            throw new RegistrationValidationException('The Membership Number is invalid.');
        }

        if (members[0].MemberStatus != 'Pending Activation') {
            throw new RegistrationValidationException('The member status is invalid.');
        }

        if (members[0].Contact.Account.PersonMobilePhone != memberInfo.request.MobilePhone) {
            throw new RegistrationValidationException('The Membership Number and phone not match.');
        }

        return members[0];
    }

    private static void updateMember(LoyaltyProgramMember member) {
        // update account
        Account wmpAccount = new Account(
                Id = member.Contact.AccountId
                , WMPUnionId__c = memberInfo.request.UnionId
                , FirstName = memberInfo.request.FirstName
                , LastName = memberInfo.request.LastName
                , AlternativeFirstName__c = memberInfo.request.AlternativeFirstName
                , AlternativeLastName__c = memberInfo.request.AlternativeLastName
                , AlternateName__c = memberInfo.request.AlternateName
            );
        update wmpAccount;

        Account a = [SELECT Id, PersonContactId FROM Account Where Id =:member.Contact.AccountId];
        memberInfo.accountDetail = a;
        memberInfo.contactDetail = [SELECT Id FROM Contact WHERE Id =:a.PersonContactId][0];

        // activate member
        member.MemberStatus = 'Active';
        if (member.RegisterSource__c == 'WeChat Mini Program') {
            // update hotel info if guest scan hotel enroll QR code
            member.RegisterProperty__c = memberInfo.transformedRequest.get('HotelId');
            member.EnrollmentDate = System.Today();
            member.RegisterDate__c = System.Today();
        }
        update member;
    }
    @TestVisible
    private static void updateTier(LoyaltyProgramMember member) {
        List<LoyaltyMemberTier> memberTiers = [SELECT Id, TierExpirationDate, ReasonForChange From LoyaltyMemberTier WHERE LoyaltyMemberId =:member.Id];
        if(!memberTiers.isEmpty()){
            LoyaltyMemberTier currentTier = memberTiers.get(0);
            // A VISA status-matched tier already carries its own +1-year expiration —
            // leave it untouched instead of re-dating it to end of this year.
            Boolean isVisaStatusMatch = currentTier.ReasonForChange != null
                && currentTier.ReasonForChange.contains(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH);
            if(isVisaStatusMatch){
                return;
            }
            Date endOfThisYear = Date.newInstance(System.today().year()+ 1, 1, 1).addDays(-1);
            currentTier.TierExpirationDate = endOfThisYear;
            DatabaseUtils.updateSObjects(new List<SObject>{ currentTier }, true);
        }
    }

    private static void validateAndTransform() {
        // null check
        if (checkNull(new List<String>{memberInfo.request.FirstName
                                        , memberInfo.request.LastName
                                        , memberInfo.request.MobilePhone
                                        , memberInfo.request.AlternativeFirstName
                                        , memberInfo.request.AlternativeLastName
                                        , memberInfo.request.AlternateName
                                        , memberInfo.request.UnionId
                                        , memberInfo.request.Source
                                       })) {
            throw new RegistrationValidationException('required fields are missing.');
        } 

        String mobilePhone = memberInfo.request.MobilePhone;
        if (!checkMobilePhoneFormat(mobilePhone)) {
            throw new RegistrationValidationException('Mobile Phone format is invalid.');
        }

        if (checkExistingUser(mobilePhone)) {
            throw new RegistrationValidationException('The Mobile Phone already exists.');
        }

        memberInfo.transformedRequest = new Map<String, String>();
        // member User username and email will be formatted using mobile phone
        memberInfo.transformedRequest.put('Username', mobilePhone + '@withbanyan.bg.com');
        memberInfo.transformedRequest.put('Email', mobilePhone + '@dummy.com');

        // transform hotel id to salesforce record id
        if (String.isNotBlank(memberInfo.request.Hotel)) {
            Property__c hotel = PropertySelector.selectPropertyByHotelId(memberInfo.request.Hotel);
            memberInfo.transformedRequest.put('HotelId', hotel.Id);
        }
    }

    private static Boolean checkNull(List<String> vals) {
        for (String s : vals) {
            if (String.isBlank(s) || String.isBlank(s.trim())) {
                return true;
            }
        }
        return false;
    }

    private static Boolean checkMobilePhoneFormat(String mobilePhone) {
        String mobilePhoneFormatReg = '^\\+\\d+$'; // start with '+' then followed by any lenght digits, no whitespace
        return Pattern.matches(mobilePhoneFormatReg, mobilePhone);
    }

    private static Boolean checkExistingUser(String mobilePhone) {
        List<User> lstUser = UserUtils.memberMobilePhoneDupeCheck(mobilePhone);
        if (lstUser != null && lstUser.size() != 0) {
            return true;
        }
        return false;
    }

    private static void createAccount() {
        ID paRTID = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
        Account newAccount = new Account(      
            FirstName = memberInfo.request.FirstName,
            LastName = memberInfo.request.LastName,
            AlternativeFirstName__c = memberInfo.request.AlternativeFirstName,
            AlternativeLastName__c = memberInfo.request.AlternativeLastName,
            AlternateName__c = memberInfo.request.AlternateName,
            WMPUnionId__c = memberInfo.request.UnionId,
            PersonEmail = memberInfo.transformedRequest.get('Email'),
            PersonMobilePhone = memberInfo.request.MobilePhone,
            RecordTypeId = paRTID,
            Number_of_Stays__c = 0,
            Stay_Count__c = 0, 
            Spend_Amount__c = 0
            );
        insert newAccount;
        
        ContactPointPhone cpp = new ContactPointPhone(
            ParentId = newAccount.Id, 
            TelephoneNumber = memberInfo.request.MobilePhone,
            UniqueKey__c = String.format('{0}-{1}', new List<String>{newAccount.Id, memberInfo.request.MobilePhone})
            );
        upsert cpp UniqueKey__c;
        
        Account a = [SELECT Id, PersonContactId FROM Account Where Id =:newAccount.Id];
        memberInfo.accountDetail = a;
        memberInfo.contactDetail = [SELECT Id FROM Contact WHERE Id =:a.PersonContactId][0];
    }
    
    private static LoyaltyProgramMember createMember() {
        // check duplicate member
        List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByPhone(memberInfo.request.MobilePhone);
        if (members != null && members.size() != 0) {
            throw new RegistrationValidationException('The Mobile Phone already exists.');
        }

        // no matching logic for existing non-member person account, create brand new
        createAccount();

        // create member
        LoyaltyProgram program = LoyaltyMembershipSelector.selectLoyaltyProgram('withBanyan');
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(program.Id, memberInfo.contactDetail.Id);
        member.MemberStatus = 'Active';
        member.RegisterSource__c = memberInfo.request.Source;
        member.RegisterProperty__c = memberInfo.transformedRequest.get('HotelId');
        insert member;

        updateTier(member);

        // update account member info
        Account memberAccount = new Account(
            Id = memberInfo.accountDetail.Id,
            WithBanyanMembershipNumber__c = member.MembershipNumber,
            withBanyanMembership__pc = member.Id
            );
        update memberAccount;

        return member;
    }

    private static void createUser() {
        User u = new User();
        u.Username = memberInfo.transformedRequest.get('Username');
        u.Email = memberInfo.transformedRequest.get('Email');
        u.IsDummyEmail__c = true;
        u.FirstName = memberInfo.request.FirstName;
        u.LastName = memberInfo.request.LastName;
        u.MobilePhone = memberInfo.request.MobilePhone;
        u.Alias = u.FirstName.length() > 8 ? u.FirstName.substring(0, 8) : u.FirstName;
        u.LanguageLocaleKey = UserInfo.getLanguage();
        u.LocaleSidKey = UserInfo.getLocale();
        u.EmailEncodingKey = 'UTF-8';
        u.TimeZoneSidKey = UserInfo.getTimezone().getID();
        u.ContactId = memberInfo.contactDetail.Id;
        u.ProfileId = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest'].Id;
        insert u;
        
        memberInfo.userDetail = u;
    }

    public class MemberEnrollmentRequest {
        // first name (pinyin for Chinese)
        public String FirstName {get;set;}
        // last name (pinyin for Chinese)
        public String LastName {get;set;}
        // first name (local)
        public String AlternativeFirstName {get;set;}
        // last name (local)
        public String AlternativeLastName {get;set;}
        // full name (local)
        public String AlternateName {get;set;}
        // WeChat Union Id
        public String UnionId {get;set;}
        // mobile phone (format +[Country Code][Phone Number], ex +8613800138000)
        public String MobilePhone {get;set;}
        // registration source
        public String Source {get;set;}
        // registration hotle
        public String Hotel {get;set;}
        // member number with status = Pending Activation
        public String MembershipNumber {get;set;}
    }
    
    public class MemberInfo {
        public MemberEnrollmentRequest request {get;set;}
        public Map<String, String> transformedRequest {get;set;}
        public Account accountDetail {get;set;}
        public Contact contactDetail {get;set;}
        public User userDetail {get;set;}
        public LoyaltyProgramMember memberDetail {get;set;}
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
        data.put('Username', memberInfo.userDetail.Username);
        data.put('AccountId', memberInfo.accountDetail.Id);
        successResponse.put('data', data);
        res.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }

    public class RegistrationValidationException extends Exception {}
}
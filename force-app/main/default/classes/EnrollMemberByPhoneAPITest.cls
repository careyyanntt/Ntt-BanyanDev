/**
 * Test class for EnrollMemberByPhoneAPI.
 *
 * History:
 * 2026-07-31: DigitalAlchemy
 * Added updateTier coverage (testUpdateTier_SetsEndOfYearForNonVisaTier,
 * testUpdateTier_PreservesVisaStatusMatchDate) — previously zero direct coverage, since
 * testActivate's member is always RegisterSource__c = 'WeChat Mini Program', which trips the
 * legacy-member bypass and never reaches updateTier through the REST entry point.
 *
 */
@isTest
public class EnrollMemberByPhoneAPITest {
    @testSetup
    static void setUp() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'HOTEL001',
            PMSInstance__c = 'INSTANCE1',
            PMSHotelId__c = 'HOTEL001'
        );
        insert property;
    }

    private static Map<String, Object> queryMemberByPhone(String phone) {
        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.addParameter('verificationmethod', 'phone');
        req.addParameter('value', phone);
        RestContext.request = req;
        RestContext.response= res;

        GetUsernameAPI.query();

        Map<String, Object> resObj = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        return (Map<String, Object>)resObj.get('data');
    }

    @isTest
    private static void testRegister() {
        String phone = '+8610000000000';
        Map<String, Object> resObj = queryMemberByPhone(phone);
        Assert.isNull(resObj.get('MembershipNumber'));

        String firstName = 'firstname';
        String lastName = 'lastname';
        String alternativeFirstName = 'alterfirstname';
        String alternativeLastName = 'alterlastname';
        String alternateName = alternativeLastName + alternativeFirstName;
        String personMobilePhone = phone;
        String unionId = 'some union id';
        String source = 'WeChat Mini Program';

        Map<String, String> reqBody = new Map<String, String>();
        reqBody.put('FirstName', firstName);
        reqBody.put('LastName', lastName);
        reqBody.put('MobilePhone', personMobilePhone);
        reqBody.put('AlternativeFirstName', alternativeFirstName);
        reqBody.put('AlternativeLastName', alternativeLastName);
        reqBody.put('AlternateName', alternateName);
        reqBody.put('UnionId', unionId);
        reqBody.put('Source', source);
        reqBody.put('Hotel', 'HOTEL001');


        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.requestBody     = Blob.valueOf(JSON.serialize(reqBody));
        RestContext.request = req;
        RestContext.response= res;

        EnrollMemberByPhoneAPI.enrollMember();
    }

    @isTest
    private static void testActivate() {
        String phone = '+8610000000000';
        createPendingActivationMember(phone);
        Map<String, Object> resObj = queryMemberByPhone(phone);
        System.debug(resObj);
        Assert.isNotNull(resObj.get('MembershipNumber'));
        Assert.isNull(resObj.get('Username'));
        List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByPhone(phone);

        String firstName = 'firstnameupd';
        String lastName = 'lastnameupd';
        String alternativeFirstName = 'alterfirstnameupd';
        String alternativeLastName = 'alterlastnameupd';
        String alternateName = alternativeLastName + alternativeFirstName;
        String personMobilePhone = phone;
        String unionId = EncodingUtil.base64Encode(Blob.valueof(personMobilePhone));
        String source = 'WeChat Mini Program';

        Map<String, String> reqBody = new Map<String, String>();
        reqBody.put('FirstName', firstName);
        reqBody.put('LastName', lastName);
        reqBody.put('MobilePhone', personMobilePhone);
        reqBody.put('AlternativeFirstName', alternativeFirstName);
        reqBody.put('AlternativeLastName', alternativeLastName);
        reqBody.put('AlternateName', alternateName);
        reqBody.put('UnionId', unionId);
        reqBody.put('Source', source);
        reqBody.put('Hotel', 'HOTEL001');
        reqBody.put('MembershipNumber', String.valueOf(resObj.get('MembershipNumber')));

        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.requestBody     = Blob.valueOf(JSON.serialize(reqBody));
        RestContext.request = req;
        RestContext.response= res;

        EnrollMemberByPhoneAPI.enrollMember();
    }

    private static void createPendingActivationMember(String phone) {
        ID paRTID = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
        String firstName = 'firstname';
        String lastName = 'lastname';
        String alternativeFirstName = 'alterfirstname';
        String alternativeLastName = 'alterlastname';
        String alternateName = alternativeLastName + alternativeFirstName;
        String personMobilePhone = phone;
        String unionId = EncodingUtil.base64Encode(Blob.valueof(personMobilePhone));
                
        Account newAccount = new Account(      
            FirstName = firstName,
            LastName = lastName,
            AlternativeFirstName__c = alternativeFirstName,
            AlternativeLastName__c = alternativeLastName,
            AlternateName__c = alternateName,
            WMPUnionId__c = unionId,
            PersonEmail = personMobilePhone + '@dummy.com',
            PersonMobilePhone = personMobilePhone,
            RecordTypeId = paRTID,
            Number_of_Stays__c = 0,
            Stay_Count__c = 0, 
            Spend_Amount__c = 0
            );
        insert newAccount;

        Account createdAccount = [select PersonContactId from account where id =: newAccount.Id];

        LoyaltyProgram program = LoyaltyMembershipSelector.selectLoyaltyProgram(LoyaltyMembershipSelector.WITH_BANYAN);
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(program.Id, createdAccount.PersonContactId);
        member.RegisterSource__c = 'WeChat Mini Program';
        insert member;

        Account memberAccount = new Account(
            Id = newAccount.Id,
            WithBanyanMembershipNumber__c = member.MembershipNumber,
            withBanyanMembership__pc = member.Id
            );
        update memberAccount;
    }

    // updateTier is exercised directly here since testActivate's member is always
    // RegisterSource__c = 'WeChat Mini Program', which trips the legacy-member bypass in
    // activateMember() and never reaches updateTier through the REST entry point.
    @isTest
    private static void testUpdateTier_SetsEndOfYearForNonVisaTier() {
        LoyaltyProgramMember member = createActiveMemberWithTier(null);

        Test.startTest();
        EnrollMemberByPhoneAPI.updateTier(member);
        Test.stopTest();

        Date expectedEndOfYear = Date.newInstance(System.today().year() + 1, 1, 1).addDays(-1);
        LoyaltyMemberTier reloaded = [SELECT TierExpirationDate FROM LoyaltyMemberTier WHERE LoyaltyMemberId = :member.Id];
        Assert.areEqual(expectedEndOfYear, reloaded.TierExpirationDate, 'Tier expiration should be set to the end of the current year');
    }

    // A VISA status-matched tier already carries its own +1-year expiration and must not be
    // re-dated to end of this year on phone/WMP activation or registration.
    @isTest
    private static void testUpdateTier_PreservesVisaStatusMatchDate() {
        LoyaltyProgramMember member = createActiveMemberWithTier(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH);
        Date visaExpiration = [SELECT TierExpirationDate FROM LoyaltyMemberTier WHERE LoyaltyMemberId = :member.Id].TierExpirationDate;

        Test.startTest();
        EnrollMemberByPhoneAPI.updateTier(member);
        Test.stopTest();

        LoyaltyMemberTier reloaded = [SELECT TierExpirationDate FROM LoyaltyMemberTier WHERE LoyaltyMemberId = :member.Id];
        Assert.areEqual(visaExpiration, reloaded.TierExpirationDate,
            'VISA status-matched tier expiration must not be overwritten to end of this year');
    }

    private static LoyaltyProgramMember createActiveMemberWithTier(String reasonForChange) {
        ID paRTID = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
        Account newAccount = new Account(
            FirstName = 'Tier',
            LastName = 'Test',
            PersonEmail = 'tier.test@dummy.com',
            PersonMobilePhone = '+8619999999999',
            RecordTypeId = paRTID,
            Number_of_Stays__c = 0,
            Stay_Count__c = 0,
            Spend_Amount__c = 0
        );
        insert newAccount;
        Account createdAccount = [SELECT PersonContactId FROM Account WHERE Id = :newAccount.Id];

        LoyaltyProgram program = LoyaltyMembershipSelector.selectLoyaltyProgram(LoyaltyMembershipSelector.WITH_BANYAN);
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(program.Id, createdAccount.PersonContactId);
        member.MemberStatus = 'Active';
        insert member;

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'Test Tier Group',
            LoyaltyProgramId = program.Id,
            TierPeriodUnit = 'Years',
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            ExtendExpiration = 'None',
            QpResetFrequency = 99,
            QpResetPeriod = 'Years'
        );
        insert tierGroup;
        LoyaltyTier tier = new LoyaltyTier(
            Name = 'Explorer',
            APIName__c = 'EXPLORER',
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1
        );
        insert tier;

        LoyaltyMemberTier memberTier = new LoyaltyMemberTier(
            Name = 'Explorer',
            LoyaltyMemberId = member.Id,
            LoyaltyTierId = tier.Id,
            EffectiveDate = System.today(),
            TierExpirationDate = Date.newInstance(System.today().year() + 2, 1, 1).addDays(-1),
            ReasonForChange = reasonForChange
        );
        insert memberTier;

        return member;
    }

    @isTest
    private static void testException() {
        String firstName = 'verylooooooooooooooooooooooooooooooooooooongfirstname';
        String lastName = 'lastname';
        String alternativeFirstName = 'alterfirstname';
        String alternativeLastName = 'alterlastname';
        String alternateName = alternativeLastName + alternativeFirstName;
        String personMobilePhone = '+8610000000000';
        String unionId = EncodingUtil.base64Encode(Blob.valueof(personMobilePhone));
        String source = 'WeChat Mini Program';

        Map<String, String> reqBody = new Map<String, String>();
        reqBody.put('FirstName', firstName);
        reqBody.put('LastName', lastName);
        reqBody.put('MobilePhone', personMobilePhone);
        reqBody.put('AlternativeFirstName', alternativeFirstName);
        reqBody.put('AlternativeLastName', alternativeLastName);
        reqBody.put('AlternateName', alternateName);
        reqBody.put('UnionId', unionId);
        reqBody.put('Source', source);
        reqBody.put('Hotel', 'HOTEL001');


        RestRequest req   = new RestRequest();
        RestResponse res    = new RestResponse();
        req.requestBody     = Blob.valueOf(JSON.serialize(reqBody));
        RestContext.request = req;
        RestContext.response= res;

        EnrollMemberByPhoneAPI.enrollMember();
    }
}
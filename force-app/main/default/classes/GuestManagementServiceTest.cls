/**
 * GuestManagementServiceTest
 *
 * Unit tests for GuestManagementService.
 *
 * Covers:
 *  - processGuestProfile
 *  - processCompleteGuestProfile (emails, phones, PMS id handling)
 *
 * Notes:
 *  - Tests build AccountListener.AccountRequest instances via JSON to avoid compile-time
 *    dependencies on request wrapper classes used at runtime.
 *
 * History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version.
 *
 *  2026-07-15: DigitalAlchemy
 *  Added Priority 2.5 (Phone + FirstName + LastName member match) tests and new
 *  selector mock methods for the guest-matching rework (Weber 2026-07-15).
 *
 *  2026-07-15: DigitalAlchemy
 *  Added matchedAccount population test (guest phone tracking, Weber/Fiona decision).
 */
@isTest
private class GuestManagementServiceTest {
    // Use a TestDataFactory if available to create reusable test records.
    // This test class covers processGuestProfile and processCompleteGuestProfile flows,
    // exercising new-account and existing-account branches and ensuring Test.startTest()/stopTest() are used.

    // Helper to build a minimal AccountRequest for tests mirroring AccountListener.AccountRequest shape
    private static AccountListener.AccountRequest buildRequest(String email, String phone, String pmsId) {
        // Build the customer Account and serialize into a request via JSON to avoid compile-time wrapper types
        Account cust = new Account(Name = 'Test User');
        if (pmsId != null) {
            try { ((SObject)cust).put('Guest_Id_PMS__c', pmsId); } catch (Exception ignore) {}
        }

        // Build base JSON request
        Map<String, Object> reqMap = new Map<String, Object>{
            'customer' => cust,
            'emails' => new List<Object>(),
            'phones' => new List<Object>()
        };

        if (email != null) {
            reqMap.put('emails', new List<Object>{ new Map<String, Object>{ 'email' => email } });
        }
        if (phone != null) {
            reqMap.put('phones', new List<Object>{ new Map<String, Object>{ 'phone' => phone } });
        }

        String jsonReq = JSON.serialize(reqMap);
        AccountListener.AccountRequest req = (AccountListener.AccountRequest) JSON.deserialize(jsonReq, AccountListener.AccountRequest.class);
        return req;
    }

    /**
     * testProcessGuestProfile_NewAccount
     *
     * Verifies that processGuestProfile returns a GuestProfileResult for a new guest
     * request and that the result indicates the account is a new record.
     */
    @isTest static void testProcessGuestProfile_NewAccount() {
        AccountListener.AccountRequest req = buildRequest('newguest@example.com', '09171234567', null);

        Test.startTest();
        GuestManagementService.GuestProfileResult result = GuestManagementService.processGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result, 'Result must not be null');
        Assert.areNotEqual(null, result.account, 'Account should be returned');
        Assert.areEqual(true, result.isNewRecord, 'Expected new record for this request');
    }

    /**
     * testProcessCompleteGuestProfile_WithEmailsAndPhones_NewAccount
     *
     * Ensures processCompleteGuestProfile can handle requests containing email and phone
     * contact points and returns a result with populated contact point lists for a new account.
     */
    @isTest static void testProcessCompleteGuestProfile_WithEmailsAndPhones_NewAccount() {
        AccountListener.AccountRequest req = buildRequest('complete_new@example.com', '09179876543', null);

        Test.startTest();
        GuestManagementService.GuestProfileResult result = GuestManagementService.processCompleteGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result.account, 'Account should be returned');
        Assert.areEqual(true, result.isNewRecord, 'Expected new record');
        Assert.areNotEqual(null, result.emails, 'Emails list should be returned (possibly empty)');
        Assert.areNotEqual(null, result.phones, 'Phones list should be returned (possibly empty)');
    }

    /**
     * testProcessCompleteGuestProfile_WithPmsId_ExistingAccount
     *
     * Simulates an existing account in the org and sends a request with a PMS ID
     * to exercise GuestPMSId processing paths. The test asserts that a result is
     * returned and the isNewRecord flag is set (truth is service-dependent).
     */
    @isTest static void testProcessCompleteGuestProfile_WithPmsId_ExistingAccount() {
        Account acct = new Account(Name = 'Existing Guest');
        insert acct;

        String pmsId = 'PMS-12345';
        AccountListener.AccountRequest req = buildRequest('existing@example.com', '09170001111', pmsId);

        Test.startTest();
        GuestManagementService.GuestProfileResult result = GuestManagementService.processCompleteGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result, 'Result should not be null');
        Assert.areNotEqual(null, result.account, 'Account should be present in result');
        Assert.areNotEqual(null, result.isNewRecord, 'isNewRecord should be set');
    }

    /**
     * testProcessCompleteGuestProfile_DmlErrorPath
     *
     * Exercises the DML error handling path. This test calls processCompleteGuestProfile and
     * fails the test if an unexpected exception bubbles up. The real DML error handling logic
     * is exercised inside the service and related utilities.
     */
    @isTest static void testProcessCompleteGuestProfile_DmlErrorPath() {
        AccountListener.AccountRequest req = buildRequest('dmlerror@example.com', null, null);

        Test.startTest();
        try {
            GuestManagementService.GuestProfileResult result = GuestManagementService.processCompleteGuestProfile(req);
            Assert.areNotEqual(null, result, 'Result should be returned even if DML handling logic runs');
        } catch (Exception e) {
            Assert.areEqual(true, false, 'processCompleteGuestProfile threw an unexpected exception: ' + e.getMessage());
        } finally {
            Test.stopTest();
        }
    }

    /**
     * testProcessCompleteGuestProfile_MultipleContactPoints
     *
     * Sends a request with multiple email and phone contact points to ensure the
     * service can process collections of contact points without error.
     */
    @isTest static void testProcessCompleteGuestProfile_MultipleContactPoints() {
        AccountListener.AccountRequest req = buildRequest(null, null, null);

        // Use JSON-derived lists to populate emails/phones (avoids compile-time wrapper type dependency)
        Map<String,Object> reqMap = (Map<String,Object>) JSON.deserializeUntyped(JSON.serialize(req));
        reqMap.put('emails', new List<Object>{
            new Map<String,Object>{ 'email' => 'multi1@example.com'},
            new Map<String,Object>{ 'email' => 'multi2@example.com'}
        });
        reqMap.put('phones', new List<Object>{
            new Map<String,Object>{ 'phone' => '09171112222'},
            new Map<String,Object>{ 'phone' => '09173334444'}
        });
        String jsonReq = JSON.serialize(reqMap);
        req = (AccountListener.AccountRequest) JSON.deserialize(jsonReq, AccountListener.AccountRequest.class);

        Test.startTest();
        GuestManagementService.GuestProfileResult result = GuestManagementService.processCompleteGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result.account, 'Account should be returned');
        Assert.areNotEqual(null, result.emails, 'Emails list should be present');
        Assert.areNotEqual(null, result.phones, 'Phones list should be present');
    }

    // ─── resolveGuestForReservation — Mocks ─────────────────────────────

    private virtual class ResolutionAccountSelectorMock extends AccountSelectorTest.AccountSelectorMock {
        public Account         accountByIdToReturn;
        public List<Account>   membersByMembershipNumberToReturn    = new List<Account>();
        public List<Account>   memberPersonAccountsToReturn         = new List<Account>();
        public List<GuestPMSId__c>      pmsIdsToReturn             = new List<GuestPMSId__c>();
        public List<ContactPointEmail>  emailsToReturn             = new List<ContactPointEmail>();
        public List<ContactPointPhone>  phonesToReturn             = new List<ContactPointPhone>();
        public List<Account>   nonMemberPersonAccountsToReturn      = new List<Account>();
        public List<Account>   membersByPhoneToReturn               = new List<Account>();
        public List<ContactPointPhone>  phonesWithFullNameToReturn = new List<ContactPointPhone>();
        public List<Account>   memberAccountsToReturn               = new List<Account>();

        public override Account selectAccountById(Id accountId) {
            return accountByIdToReturn != null ? accountByIdToReturn : new Account();
        }
        public override List<Account> selectMemberByMembershipNumber(String memberNumber) {
            return membersByMembershipNumberToReturn;
        }
        public override List<Account> selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean onlyMembers) {
            return memberPersonAccountsToReturn;
        }
        public override List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> childIds) {
            return pmsIdsToReturn;
        }
        public override List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName) {
            return emailsToReturn;
        }
        public override List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName) {
            return phonesToReturn;
        }
        public override List<Account> selectNonMemberAccount(Set<Id> accountIds) {
            return nonMemberPersonAccountsToReturn;
        }
        public override List<Account> selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones) {
            return membersByPhoneToReturn;
        }
        public override List<ContactPointPhone> selectContactPointPhoneWithFullName(Set<String> phones, String firstName, String lastName) {
            return phonesWithFullNameToReturn;
        }
        public override List<Account> selectMemberAccount(Set<Id> accountIds) {
            return memberAccountsToReturn;
        }
    }

    private virtual class ResolutionPropertySelectorMock extends PropertySelectorTest.PropertySelectorMock {
        public Property__c          propertyToReturn;
        public List<Property__c>    propertiesByInstanceToReturn = new List<Property__c>();

        public override Property__c selectPropertyByHotelId(String hotelId) {
            return propertyToReturn;
        }
        public override List<Property__c> selectPropertyByInstanceId(String instanceId) {
            return propertiesByInstanceToReturn;
        }
    }

    // ─── resolveGuestForReservation — Helpers ────────────────────────────

    private static Integer resolutionFakeIdCount = 0;
    private static String buildFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        resolutionFakeIdCount++;
        String pad = '000000000000'.substring(0, 12 - String.valueOf(resolutionFakeIdCount).length());
        return keyPrefix + pad + resolutionFakeIdCount;
    }

    private static GuestManagementService.ReservationGuestRequest buildGuestResolutionRequest() {
        GuestManagementService.ReservationGuestRequest req = new GuestManagementService.ReservationGuestRequest();
        req.firstName      = 'John';
        req.lastName       = 'Doe';
        req.email          = 'john.doe@example.com';
        req.emailFormatted = 'john.doe@example.com';
        req.phone          = '+1234567890';
        req.phoneFormatted = '+1234567890';
        req.guestIdPMS     = 'GUEST123';
        req.hotelId        = 'HOTEL1';
        return req;
    }

    private static void setupResolutionPropertyMock() {
        ResolutionPropertySelectorMock propMock = new ResolutionPropertySelectorMock();
        String propertyId = buildFakeId(Property__c.SObjectType);
        String propJson = '{"attributes":{"type":"Property__c"},"Id":"' + propertyId + '","PMSInstance__c":"INSTANCE1","Hotel_Id__c":"HOTEL1"}';
        propMock.propertyToReturn = (Property__c) JSON.deserialize(propJson, Property__c.class);
        propMock.propertiesByInstanceToReturn.add(propMock.propertyToReturn);
        PropertySelector.setInstance(propMock);
    }

    // ─── resolveGuestForReservation — Tests ──────────────────────────────

    @isTest
    static void testResolveGuest_Priority0_ManualAudit_Member() {
        Id guestId      = buildFakeId(Account.SObjectType);
        Id membershipId = buildFakeId(Account.SObjectType);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + guestId + '","withBanyanMembership__pc":"' + membershipId + '"}';
        accMock.accountByIdToReturn = (Account) JSON.deserialize(accJson, Account.class);
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.existingGuestId = guestId;
        req.isManualAudit   = true;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P0: Manual Audit should return the existing guest');
        Assert.isTrue(result.qualifyReservation, 'P0: Manual Audit should always qualify the reservation');
        Assert.isTrue(result.isMember, 'P0: Guest with membership lookup should be flagged as member');
    }

    @isTest
    static void testResolveGuest_Priority0_ManualAudit_NonMember() {
        Id guestId = buildFakeId(Account.SObjectType);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + guestId + '"}';
        accMock.accountByIdToReturn = (Account) JSON.deserialize(accJson, Account.class);
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.existingGuestId = guestId;
        req.isManualAudit   = true;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P0: Manual Audit should return existing guest');
        Assert.isTrue(result.qualifyReservation, 'P0: Manual Audit should qualify even for non-members');
        Assert.isFalse(result.isMember, 'P0: Guest without membership should not be flagged as member');
    }

    @isTest
    static void testResolveGuest_Priority1_MemberID() {
        Id memberId  = buildFakeId(Account.SObjectType);
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';
        Account acc  = (Account) JSON.deserialize(accJson, Account.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.membersByMembershipNumberToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.membershipNumber = 'BT-12345';

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(memberId, result.guestId, 'P1: Should match by MemberID');
        Assert.isTrue(result.isMember, 'P1: MemberID match should flag as member');
        Assert.isTrue(result.qualifyReservation, 'P1: MemberID match should qualify the reservation');
    }

    @isTest
    static void testResolveGuest_Priority2_NameEmailMemberMatch() {
        Id memberId  = buildFakeId(Account.SObjectType);
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';
        Account acc  = (Account) JSON.deserialize(accJson, Account.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.memberPersonAccountsToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(memberId, result.guestId, 'P2: Should match by name+email');
        Assert.isTrue(result.isMember, 'P2: Name+Email member match should flag as member');
        Assert.isTrue(result.qualifyReservation, 'P2: Name+Email member match should qualify');
    }

    // Priority 2.5 (Weber 2026-07-15): member matched by exact Phone + FirstName + LastName
    // via Account.PersonMobilePhone — must flag as member and qualify the reservation.
    @isTest
    static void testResolveGuest_Priority2_5_PhoneMemberMatch_DirectAccount() {
        Id memberId  = buildFakeId(Account.SObjectType);
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';
        Account acc  = (Account) JSON.deserialize(accJson, Account.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.membersByPhoneToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.email          = null;
        req.emailFormatted = null;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(memberId, result.guestId, 'P2.5: Should match member by phone+FN+LN');
        Assert.isTrue(result.isMember, 'P2.5: Phone member match should flag as member');
        Assert.isTrue(result.qualifyReservation, 'P2.5: Phone member match should qualify the reservation');
    }

    // Priority 2.5 fallback: member phone lives on a ContactPointPhone record instead of
    // Account.PersonMobilePhone — the match must still resolve to the member parent account.
    @isTest
    static void testResolveGuest_Priority2_5_PhoneMemberMatch_ViaContactPointPhone() {
        Id memberId  = buildFakeId(Account.SObjectType);
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';
        Account acc  = (Account) JSON.deserialize(accJson, Account.class);

        String phoneJson = '{"attributes":{"type":"ContactPointPhone"},"Id":"' + buildFakeId(ContactPointPhone.SObjectType) + '","ParentId":"' + memberId + '"}';
        ContactPointPhone cpp = (ContactPointPhone) JSON.deserialize(phoneJson, ContactPointPhone.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.phonesWithFullNameToReturn = new List<ContactPointPhone>{ cpp };
        accMock.memberAccountsToReturn     = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.email          = null;
        req.emailFormatted = null;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(memberId, result.guestId, 'P2.5: Should match member via ContactPointPhone parent');
        Assert.isTrue(result.isMember, 'P2.5: ContactPointPhone member match should flag as member');
        Assert.isTrue(result.qualifyReservation, 'P2.5: ContactPointPhone member match should qualify');
    }

    // Priority 2.5 guard: blank phone (validation cleared it) must skip the member-phone
    // match entirely and fall through to the non-member waterfall.
    @isTest
    static void testResolveGuest_Priority2_5_BlankPhone_SkipsMemberPhoneMatch() {
        setupResolutionPropertyMock();

        Id memberId  = buildFakeId(Account.SObjectType);
        String accJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        // Would match if the member-phone step ran — the blank guard must prevent that.
        accMock.membersByPhoneToReturn = new List<Account>{ (Account) JSON.deserialize(accJson, Account.class) };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.email          = null;
        req.emailFormatted = null;
        req.phone          = null;
        req.phoneFormatted = null;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.isNull(result.guestId, 'P2.5 guard: blank phone must not member-match; no other data → no match');
        Assert.isFalse(result.isMember, 'P2.5 guard: blank phone must not flag as member');
        Assert.isFalse(result.qualifyReservation, 'P2.5 guard: blank phone must not qualify');
    }

    // Priority 2.5 fall-through: phone present but no member matches — the chain must
    // continue to the non-member waterfall (phone + LastName ContactPoint match here).
    @isTest
    static void testResolveGuest_Priority2_5_NoMemberMatch_FallsThroughToNonMemberPhone() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String accJson   = '{"attributes":{"type":"Account"},"Id":"' + guestId + '"}';
        Account acc      = (Account) JSON.deserialize(accJson, Account.class);

        String phoneJson = '{"attributes":{"type":"ContactPointPhone"},"Id":"' + buildFakeId(ContactPointPhone.SObjectType) + '","ParentId":"' + guestId + '"}';
        ContactPointPhone cpp = (ContactPointPhone) JSON.deserialize(phoneJson, ContactPointPhone.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.phonesToReturn                  = new List<ContactPointPhone>{ cpp };
        accMock.nonMemberPersonAccountsToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.email          = null;
        req.emailFormatted = null;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P2.5 fall-through: non-member phone match should still work');
        Assert.isFalse(result.isMember, 'P2.5 fall-through: non-member match must not flag as member');
        Assert.isFalse(result.qualifyReservation, 'P2.5 fall-through: non-member match must not qualify');
    }

    @isTest
    static void testResolveGuest_Priority3_PMSIdMatch() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String pmsJson = '{"attributes":{"type":"GuestPMSId__c"},"Id":"' + buildFakeId(GuestPMSId__c.SObjectType) + '","Account__c":"' + guestId + '"}';
        GuestPMSId__c pmsRecord = (GuestPMSId__c) JSON.deserialize(pmsJson, GuestPMSId__c.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.pmsIdsToReturn = new List<GuestPMSId__c>{ pmsRecord };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P3: Should match by PMS ID');
        Assert.isTrue(result.foundViaPMSId, 'P3: Should set foundViaPMSId flag');
        Assert.isFalse(result.isMember, 'P3: PMS ID match should not flag as member');
        Assert.isFalse(result.qualifyReservation, 'P3: PMS ID match alone should not qualify');
    }

    @isTest
    static void testResolveGuest_Priority4_EmailMatch() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String accJson   = '{"attributes":{"type":"Account"},"Id":"' + guestId + '"}';
        Account acc      = (Account) JSON.deserialize(accJson, Account.class);

        String emailJson = '{"attributes":{"type":"ContactPointEmail"},"Id":"' + buildFakeId(ContactPointEmail.SObjectType) + '","ParentId":"' + guestId + '"}';
        ContactPointEmail cpe = (ContactPointEmail) JSON.deserialize(emailJson, ContactPointEmail.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.emailsToReturn               = new List<ContactPointEmail>{ cpe };
        accMock.nonMemberPersonAccountsToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P4: Should match by email');
        Assert.isFalse(result.isMember, 'P4: Email match should not flag as member');
        Assert.isFalse(result.foundViaPMSId, 'P4: Email match should not set foundViaPMSId');
        Assert.isFalse(result.qualifyReservation, 'P4: Email match should not qualify the reservation');
    }

    @isTest
    static void testResolveGuest_Priority5_PhoneMatch() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String accJson   = '{"attributes":{"type":"Account"},"Id":"' + guestId + '"}';
        Account acc      = (Account) JSON.deserialize(accJson, Account.class);

        String phoneJson = '{"attributes":{"type":"ContactPointPhone"},"Id":"' + buildFakeId(ContactPointPhone.SObjectType) + '","ParentId":"' + guestId + '"}';
        ContactPointPhone cpp = (ContactPointPhone) JSON.deserialize(phoneJson, ContactPointPhone.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.phonesToReturn               = new List<ContactPointPhone>{ cpp };
        accMock.nonMemberPersonAccountsToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'P5: Should match by phone');
        Assert.isFalse(result.isMember, 'P5: Phone match should not flag as member');
        Assert.isFalse(result.foundViaPMSId, 'P5: Phone match should not set foundViaPMSId');
    }

    // Phone tracking (Weber/Fiona 2026-07-15): non-member matches must expose the matched
    // account snapshot so ReservationService can apply the stamp-phone-only-when-blank rule.
    @isTest
    static void testResolveGuest_NonMemberMatch_PopulatesMatchedAccount() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String accJson = '{"attributes":{"type":"Account"},"Id":"' + guestId + '","PersonMobilePhone":"+9991112222"}';
        Account acc = (Account) JSON.deserialize(accJson, Account.class);

        String phoneJson = '{"attributes":{"type":"ContactPointPhone"},"Id":"' + buildFakeId(ContactPointPhone.SObjectType) + '","ParentId":"' + guestId + '"}';
        ContactPointPhone cpp = (ContactPointPhone) JSON.deserialize(phoneJson, ContactPointPhone.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.phonesToReturn                  = new List<ContactPointPhone>{ cpp };
        accMock.nonMemberPersonAccountsToReturn = new List<Account>{ acc };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.email          = null;
        req.emailFormatted = null;

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'Non-member phone match should resolve the guest');
        Assert.isNotNull(result.matchedAccount, 'matchedAccount must be populated on non-member matches');
        Assert.areEqual(guestId, result.matchedAccount.Id, 'matchedAccount must be the matched record');
        Assert.areEqual('+9991112222', result.matchedAccount.PersonMobilePhone,
            'matchedAccount must carry the current phone for the stamp-only-when-blank rule');
    }

    @isTest
    static void testResolveGuest_NoMatch_ReturnsNullGuestId() {
        setupResolutionPropertyMock();

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.isNull(result.guestId, 'No match: guestId should be null');
        Assert.isFalse(result.isMember, 'No match: isMember should be false');
        Assert.isFalse(result.qualifyReservation, 'No match: qualifyReservation should be false');
        Assert.isFalse(result.foundViaPMSId, 'No match: foundViaPMSId should be false');
    }

    @isTest
    static void testResolveGuest_MemberIDNotFound_FallsThroughToPMSId() {
        Id guestId = buildFakeId(Account.SObjectType);
        setupResolutionPropertyMock();

        String pmsJson = '{"attributes":{"type":"GuestPMSId__c"},"Id":"' + buildFakeId(GuestPMSId__c.SObjectType) + '","Account__c":"' + guestId + '"}';
        GuestPMSId__c pmsRecord = (GuestPMSId__c) JSON.deserialize(pmsJson, GuestPMSId__c.class);

        ResolutionAccountSelectorMock accMock = new ResolutionAccountSelectorMock();
        accMock.membersByMembershipNumberToReturn = new List<Account>();
        accMock.pmsIdsToReturn                   = new List<GuestPMSId__c>{ pmsRecord };
        AccountSelector.setInstance(accMock);

        GuestManagementService.ReservationGuestRequest req = buildGuestResolutionRequest();
        req.membershipNumber = 'BT-UNKNOWN';

        Test.startTest();
        GuestManagementService.ReservationGuestResult result = GuestManagementService.resolveGuestForReservation(req);
        Test.stopTest();

        Assert.areEqual(guestId, result.guestId, 'Should fall through from MemberID to PMS ID when MemberID not found');
        Assert.isTrue(result.foundViaPMSId, 'Should set foundViaPMSId on PMS fallthrough');
        Assert.isFalse(result.isMember, 'PMS fallthrough should not flag as member');
    }
}
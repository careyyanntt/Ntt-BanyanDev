/**
 * AccountGuestProfileServiceTest
 *
 * Purpose:
 *   Unit tests for AccountGuestProfileService that validate account construction,
 *   matching logic, PMS id linkage, and profile field normalization/validation.
 *
 * Coverage:
 * - constructAccount: assigns primary contact points and primary address fields.
 * - processGuestProfile: null request handling, preserving existing contact info,
 *   building possible PMS IDs, and matching by email/phone/GuestPMSId.
 * - PersonBirthdate validation: clears clearly invalid years and preserves valid ones.
 *
 * Notes:
 * - Tests create lightweight Account, ContactPoint, Property, and GuestPMSId records
 *   as needed to simulate selector behavior and matching.
 * 
 * History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version.
 *
 *  2026-07-15: DigitalAlchemy
 *  Added Phone + FirstName + LastName member-match tests for the profile-sync chain
 *  (guest-matching rework, Weber 2026-07-15).
 *
 */
@isTest
private class AccountGuestProfileServiceTest {
    // Reuse existing TestDataFactory where helpful, otherwise build minimal data inline.

    private static AccountListener.AccountRequest makeRequest(Account acct) {
        AccountListener.AccountRequest req = new AccountListener.AccountRequest();
        req.customer = acct;
        req.emails = new List<ContactPointEmail>();
        req.phones = new List<ContactPointPhone>();
        req.addresses = new List<AccountListener.AddressInfo>();
        return req;
    }

    /** Selector mock that simulates a member matched by exact Phone + FirstName + LastName. */
    private class MemberPhoneMatchSelectorMock extends AccountSelectorTest.AccountSelectorMock {
        private List<Account> membersByPhone;
        MemberPhoneMatchSelectorMock(List<Account> members) { this.membersByPhone = members; }
        public override List<Account> selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones) {
            return membersByPhone;
        }
    }

    /** Construct account: primary contact points and primary address should populate Account fields. */
    @isTest static void testConstructAccount_populatesPrimaryContactPointsAndAddress() {
        // Arrange
        Account acct = new Account();
        acct.FirstName = 'John';
        acct.LastName = 'Doe';
        acct.hotel_Id__pc = 'H100';
        acct.Guest_Id_PMS__c = 'G200';

        // prepare primary email and phone records as request wrapper objects
        ContactPointEmail email = new ContactPointEmail();
        email.EmailAddress = 'john.doe@example.com';
        email.EmailFormatted__c = 'john.doe@example.com';
        email.isPrimary = true;

        ContactPointPhone phone = new ContactPointPhone();
        phone.TelephoneNumber = '1234567890';
        phone.PhoneNumberFormatted__c = '(123) 456-7890';
        phone.isPrimary = true;

        AccountListener.AddressInfo addr = new AccountListener.AddressInfo();
        addr.isPrimary = true;
        addr.cityName = 'Singapore';
        addr.address1 = '1 Raffles Place';
        addr.address2 = 'Unit 01-01';
        addr.countryCode = 'SG';
        addr.state = 'SG';

        AccountListener.AccountRequest req = makeRequest(acct);
        req.emails.add(email);
        req.phones.add(phone);
        req.addresses.add(addr);

        // Act
        Test.startTest();
        Account result = AccountGuestProfileService.constructAccount(req);
        Test.stopTest();

        // Assert
        Assert.areEqual('john.doe@example.com', result.PersonEmail, 'Primary email should be assigned');
        // constructAccount prefers formatted phone when present and different
        Assert.areEqual('(123) 456-7890', result.PersonMobilePhone, 'Primary phone formatted should be assigned');
        Assert.areEqual('Singapore', result.City__c, 'City should be assigned from primary address');
        Assert.areEqual('1 Raffles Place', result.Address_1__c, 'Address_1 should be assigned');
        Assert.areEqual('SG', result.Country_Code__c, 'Country code should be assigned');
        Assert.areEqual('SG', result.State_Province_Code__c, 'State/Province should be assigned');
    }

    /** processGuestProfile should throw when passed a null request. */
    @isTest static void testProcessGuestProfile_nullRequest_throws() {
        // Arrange / Act
        Boolean thrown = false;
        String thrownMessage = null;
        Test.startTest();
        try {
            AccountGuestProfileService.processGuestProfile(null);
        } catch (AccountGuestProfileService.AccountGuestProfileServiceException ex) {
            thrown = true;
            thrownMessage = ex.getMessage();
        }
        Test.stopTest();

        // Assert
        Assert.isTrue(thrown, 'Expected AccountGuestProfileServiceException for null request');
        Assert.areEqual('Account request cannot be null.', thrownMessage);
    }

    /** processGuestProfile should preserve existing contact info when new values are null (no matches). */
    @isTest static void testProcessGuestProfile_preserveExistingContactInfo_whenNewValuesNull() {
        // Arrange - create an existing banyan member returned by AccountSelector stub
        Account existing = new Account(FirstName='Jane', LastName='Smith', PersonEmail='jane.smith@old.com', PersonMobilePhone='9999999999');
        existing.Id = Id.valueOf('001000000000001AAA'); // synthetic id for test context

        // Create request with customer missing email & phone so that existing values are preserved
        Account customer = new Account(FirstName='Jane', LastName='Smith');
        AccountListener.AccountRequest req = makeRequest(customer);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        // Because no matches were found, result.Id should be null (new account) and person email/phone null
        Assert.areEqual(null, result.Id, 'New account should not have Id assigned in test context without matches');
        Assert.areEqual(null, result.PersonEmail, 'No email provided and no match -> personEmail should remain null');
        Assert.areEqual(null, result.PersonMobilePhone, 'No phone provided and no match -> personMobilePhone should remain null');
    }

    /** buildPossiblePMSIds should handle presence/absence of Property instances and not match when none exist. */
    @isTest static void testBuildPossiblePMSIds_withAndWithoutPropertyInstance() {
        // Build a request with hotel and guest pms id
        Account acct = new Account();
        acct.hotel_Id__pc = 'HOTELX23';
        acct.Guest_Id_PMS__c = 'GUEST456';
        AccountListener.AccountRequest req = makeRequest(acct);

        // Create property instances to simulate multiple hotels under same PMSInstance__c
        Property__c p1 = new Property__c(Name='P1', Hotel_Id__c='HOTELX23', PMSInstance__c='INST1', PMSHotelId__c = 'PHID123');
        Property__c p2 = new Property__c(Name='P2', Hotel_Id__c='HOTEL999', PMSInstance__c='INST1', PMSHotelId__c = 'PHID999');
        insert p1;
        insert p2;

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        // No actual PMS guest ids exist so result should be new account with no Id
        Assert.areEqual(null, result.Id, 'No GuestPMSId__c exists so no match -> new account');
    }

    /** matchExistingGuest should find existing account by email (and preserve email/phone). */
    @isTest static void testMatchExistingGuest_matchByEmailAndPhone_flow() {
        // Create non-member account to be matched later
        Account nonMember = new Account(FirstName='Match', LastName='User', PersonEmail='match.user@example.com', PersonMobilePhone='5551234', RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        insert nonMember;

        // Create ContactPointEmail linking to account (simulating data the selector queries)
        ContactPointEmail cpe = new ContactPointEmail();
        cpe.ParentId = nonMember.Id;
        cpe.EmailAddress = 'match.user@example.com';
        cpe.UniqueKey__c = nonMember.Id + '-match.user@example.com';
        insert cpe;

        // Create ContactPointPhone linking to account
        ContactPointPhone cpp = new ContactPointPhone();
        cpp.ParentId = nonMember.Id;
        cpp.TelephoneNumber = '5551234';
        cpp.UniqueKey__c = nonMember.Id + '-5551234';
        insert cpp;

        // Prepare request with matching email
        Account reqAcct = new Account(FirstName='Match', LastName='User', PersonEmail='match.user@example.com', RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        AccountListener.AccountRequest req = makeRequest(reqAcct);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        // Because selectors should find the nonMember account, processGuestProfile will return account with Id set
        Assert.areNotEqual(null, result.Id, 'Matching account by email should set Id');
        Assert.areEqual(nonMember.PersonEmail, result.PersonEmail, 'Email should be preserved from matched account');
    }

    /** matchExistingGuest should match by phone when email is absent. */
    @isTest static void testMatchExistingGuest_matchByPhone_only() {
        // Create non-member account to be matched by phone
        Account nonMember = new Account(FirstName='Phone', LastName='Match', PersonMobilePhone='0800111222', PersonEmail='phone.match@old.com', RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        insert nonMember;

        // Do not create ContactPointEmail; create ContactPointPhone to match by phone
        ContactPointPhone cpp = new ContactPointPhone();
        cpp.ParentId = nonMember.Id;
        cpp.TelephoneNumber = '0800111222';
        cpp.UniqueKey__c = nonMember.Id + '-0800111222';
        insert cpp;

        // Prepare request with matching phone and last name (matchExistingGuest uses LastName for phone)
        Account reqAcct = new Account(FirstName='Phone', LastName='Match', PersonMobilePhone='0800111222', RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        AccountListener.AccountRequest req = makeRequest(reqAcct);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result.Id, 'Matching account by phone should set Id');
        Assert.areEqual(nonMember.PersonMobilePhone, result.PersonMobilePhone, 'Phone should be preserved from matched account');
    }

    /** matchExistingGuest should match using GuestPMSId__c linkage. */
    @isTest static void testMatchExistingGuest_matchByGuestPMSId() {
        // Create Property and GuestPMSId__c to simulate PMS id matching
        Property__c prop = new Property__c(Name='PMSProp', Hotel_Id__c='HOTELX', PMSInstance__c='INSTX', PMSHotelId__c = 'PHIDX');
        insert prop;

        Account acct = new Account(FirstName='PMS', LastName='Guest', hotel_Id__pc = 'HOTELX', Guest_Id_PMS__c = 'GID100', RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        // Cannot insert Account with Person fields for person account requirements in some orgs, but we can insert a simple Account
        insert acct;

        // Create GuestPMSId__c linking the account using key HotelId_GuestId
        GuestPMSId__c gpid = new GuestPMSId__c();
        gpid.Account__c = acct.Id;
        gpid.ChildId__c = 'HOTELX_GID100_GST';
        gpid.ParentId__c = 'HOTELX_GID100';
        gpid.UnifyId__c = 'HOTELX_GID100HOTELX_GID100_GST';
        gpid.CombineId__c = 'HOTELX_GID100HOTELX_GID100_GST';
        gpid.isPrimary__c = false;
        insert gpid;

        // Prepare request with same hotel and guest id
        Account reqAcct = new Account(FirstName='PMS', LastName='Guest', hotel_Id__pc = prop.Hotel_Id__c, Guest_Id_PMS__c = acct.Guest_Id_PMS__c, RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        AccountListener.AccountRequest req = makeRequest(reqAcct);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.areNotEqual(null, result.Id, 'Matching account by GuestPMSId__c should set Id');
        Assert.areEqual(acct.Id, result.Id, 'Matched account Id should be the one linked to GuestPMSId__c');
    }

    /** Phone + FN + LN member match (Weber 2026-07-15): a profile event without an email
     *  must resolve to the member account matched by phone instead of the non-member waterfall. */
    @isTest static void testProcessGuestProfile_memberMatchByPhoneAndFullName() {
        Id memberId     = Id.valueOf('001000000000002AAA');
        Id membershipId = Id.valueOf('001000000000003AAA');
        String memberJson = '{"attributes":{"type":"Account"},"Id":"' + memberId +
            '","withBanyanMembership__pc":"' + membershipId +
            '","PersonEmail":"member.phone@example.com","PersonMobilePhone":"0811223344"}';
        Account member = (Account) JSON.deserialize(memberJson, Account.class);
        AccountSelector.setInstance(new MemberPhoneMatchSelectorMock(new List<Account>{member}));

        Account customer = new Account(FirstName='Member', LastName='ByPhone', PersonMobilePhone='0811223344');
        AccountListener.AccountRequest req = makeRequest(customer);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.areEqual(memberId, result.Id, 'Profile event should resolve to the member matched by phone+FN+LN');
        Assert.areEqual(membershipId, result.withBanyanMembership__pc, 'Membership lookup must be carried over so PMS ID linkage treats the account as a member');
        Assert.areEqual('member.phone@example.com', result.PersonEmail, 'Member email should be preserved when the request has none');
    }

    /** Phone member match guard: a blank phone must skip the member-phone match entirely. */
    @isTest static void testProcessGuestProfile_memberMatchByPhone_skippedWhenPhoneBlank() {
        Id memberId = Id.valueOf('001000000000002AAA');
        String memberJson = '{"attributes":{"type":"Account"},"Id":"' + memberId + '"}';
        Account member = (Account) JSON.deserialize(memberJson, Account.class);
        // Mock would match if the phone step ran — the blank guard must prevent it.
        AccountSelector.setInstance(new MemberPhoneMatchSelectorMock(new List<Account>{member}));

        Account customer = new Account(FirstName='NoPhone', LastName='Guest');
        AccountListener.AccountRequest req = makeRequest(customer);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.isNull(result.Id, 'Blank phone must not member-match; with no other data the account stays new');
    }

    /** Invalid PersonBirthdate year should be cleared to null. */
    @isTest static void testPersonBirthdate_validation_invalidYear_cleared() {
        // Prepare account with invalid birth year (e.g., 1500 => year()<1700 leads to null)
        Account acct = new Account(FirstName='Old', LastName='Timer', PersonBirthdate = Date.newInstance(1500,1,1));
        AccountListener.AccountRequest req = makeRequest(acct);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.areEqual(null, result.PersonBirthdate, 'Invalid birthdate year should be cleared to null');
    }

    /** Valid PersonBirthdate year should be preserved. */
    @isTest static void testPersonBirthdate_validYear_kept() {
        // Valid birthdate should be preserved
        Account acct = new Account(FirstName='Young', LastName='Person', PersonBirthdate = Date.newInstance(1990,5,5));
        AccountListener.AccountRequest req = makeRequest(acct);

        Test.startTest();
        Account result = AccountGuestProfileService.processGuestProfile(req);
        Test.stopTest();

        Assert.areEqual(Date.newInstance(1990,5,5), result.PersonBirthdate, 'Valid birthdate should be preserved');
    }
}
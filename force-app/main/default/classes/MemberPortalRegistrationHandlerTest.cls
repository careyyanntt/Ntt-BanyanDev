/**
 * Test class for MemberPortalRegistrationHandler.
 *
 * History:
 * 2026-07-07: DigitalAlchemy
 * Added empty-account-list, existing-member-activation, tier-expiration-update,
 * and unexpected-error-logging tests to close the 85% coverage gap for the PROD deploy.
 *
 * 2026-07-27: DigitalAlchemy
 * Duplicate-member fix (Weber-approved design — see
 * docs/td/enrollment-member-portal-technical-design.md): existing-member test corrected to
 * use the real MemberStatus value 'Pending Activation' (was the non-standard 'Pending', which
 * only happened to pass under the old broad != 'Active' check) and its mock query extended
 * with Contact.AccountId (read by cascadeNameAndActivate). Added
 * testGetOrEnrollMember_PendingActivationMember_NameCascadesToAccount and
 * testGetOrEnrollMember_ActiveMember_NameNotOverwritten, both against the real (non-mocked)
 * RegistrationAccountService.
 *
 * 2026-08-06: DigitalAlchemy
 * Added testCreateUser_ExistingNonMemberAccount_EnrollsWithoutDescriptionError — reproduces
 * a PROD incident where a registrant matching an existing non-member Account by email threw
 * System.SObjectException: Account.Description not queried. Runs against the real (non-mocked)
 * RegistrationAccountService/AccountSelector so it exercises the exact selector whose SELECT
 * list was missing the field.
 *
 * 2026-08-10: DigitalAlchemy
 * testCreateUser_UnexpectedError_LoggedAndRethrown updated for logRegistrationError's switch to
 * IntegrationLogService.publishAsEvent (ApplicationLogEvent__e, Publish Immediately) — added
 * Test.getEventBus().deliver() before the assertion so the resulting IntegrationLog__c row is
 * queryable within the test transaction.
 *
 * 2026-08-12: DigitalAlchemy
 * Added testCreateUser_PortalOwnedAccount_ReassignedToInternalOwnerBeforeUserBuilt — end-to-end
 * coverage for the new ensureInternalAccountOwner guard (RegistrationAccountService), which
 * fixes OP_WITH_INVALID_USER_TYPE_EXCEPTION on the platform's own post-return User insert when
 * the registrant's Account is owned by a portal-type User.
 *
 * 2026-08-12: DigitalAlchemy
 * testCreateUser_PortalOwnedAccount_ReassignedToInternalOwnerBeforeUserBuilt now reads the
 * fallback owner from System_Parameter__mdt.Default.Registration_Fallback_Owner__c instead of
 * hardcoding 'Integration User', matching ensureInternalAccountOwner's move off a hardcoded
 * Apex constant.
 *
 * 2026-08-24: DigitalAlchemy
 * Added testCreateUser_UnresolvedPropertyWithNonLiteralRegisterSource_EnrollsWithoutThrowing —
 * reproduces the live PROD gap where a real Member Portal registration (RegisterSource__c =
 * 'email', RegisterProperty__c = 'CRO') still threw INVALID_FIELD after the 2026-08-14
 * EnrollmentUtils fix, because that fix's safe branch only engaged for the literal string
 * 'Member Portal'. Runs the real (non-mocked) EnrollmentUtils end-to-end through createUser.
 *
 */
@isTest
private class MemberPortalRegistrationHandlerTest {
    // Mock class for LoyaltyMembershipSelector
    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgram programToReturn;

        public override LoyaltyProgram selectLoyaltyProgram(String programName) {
            return this.programToReturn;
        }
    }

    // Returns a fixed member for selectMemberByMemberId (existing-member activation path).
    public class LoyaltyMembershipSelectorMemberIdMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgramMember memberToReturnById;

        public override List<LoyaltyProgramMember> selectMemberByMemberId(String memberId) {
            return this.memberToReturnById != null
                ? new List<LoyaltyProgramMember>{ this.memberToReturnById }
                : new List<LoyaltyProgramMember>();
        }
    }

    // Helper: builds Auth.UserData with the given email/names and attribute map.
    private static Auth.UserData buildUserData(String email, String firstName, String lastName, Map<String, String> attributeMap) {
        return new Auth.UserData(
            'testUserId',
            firstName,
            lastName,
            firstName + ' ' + lastName,
            email,
            null,
            firstName != null ? firstName.toLowerCase() : 'user',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );
    }

    @isTest
    static void testCreateUser_WithFullName() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with full_name attribute
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('full_name', 'Jane Smith');
        attributeMap.put('phone', '+9876543210');

        Auth.UserData userData = new Auth.UserData(
            'testId2',
            'change-me',
            'change-me',
            'Jane Smith',
            'jane.smith@test.com',
            null,
            'janesmith',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify name was parsed from full_name
        System.assertEquals('Jane', newUser.FirstName, 'FirstName should be parsed from full_name');
        System.assertEquals('Smith', newUser.LastName, 'LastName should be parsed from full_name');
    }
    
    @isTest static void testCreateUser_validationFailure_throws() {
        // Prepare profile
        Profile p = [SELECT Id FROM Profile LIMIT 1];
        Id profileId = p.Id;
        
        // Prepare invalid Auth.UserData (missing email) to trigger validation exception
        String jsonUd = '{"firstName":"NoEmail","lastName":"User","email":null,"attributeMap":{}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd, Auth.UserData.class);
        
        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        Boolean threw = false;
        try {
            handler.createUser(profileId, ud, null, null, null);
        } catch (Exception ex) {
            threw = true;
        }
        Test.stopTest();
        
        System.assert(threw, 'Expected createUser to throw a validation exception when email is missing');
    }

    // Empty account list from the account service throws a CustomException.
    @isTest
    static void testGetOrEnrollMember_EmptyAccountList_Throws() {
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        Auth.UserData userData = buildUserData('empty.list@example.com', 'Empty', 'List', new Map<String, String>());

        Test.startTest();
        Boolean threw = false;
        try {
            handler.getOrEnrollMember(new List<Account>(), userData, 'Member Portal', null);
        } catch (AccountUtils.CustomException ex) {
            threw = true;
            Assert.isTrue(ex.getMessage().contains('Failed to create or find account'), 'Error should explain the account failure');
        }
        Test.stopTest();

        Assert.isTrue(threw, 'Expected CustomException when account list is empty');
    }

    // Existing Pending Activation member on an account with withBanyan membership is
    // re-activated, not re-enrolled.
    @isTest
    static void testGetOrEnrollMember_ExistingMember_Activated() {
        // Real member record so the activation update DML succeeds
        Contact testContact = new Contact(FirstName = 'Existing', LastName = 'Member', Email = 'existing.member@example.com');
        insert testContact;
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = testContact.Id,
            ProgramId = program.Id,
            EnrollmentDate = System.today(),
            MembershipNumber = 'WB25004321',
            MemberStatus = 'Pending Activation'
        );
        insert member;

        LoyaltyMembershipSelectorMemberIdMock loyaltyMock = new LoyaltyMembershipSelectorMemberIdMock();
        // Contact.AccountId is required by cascadeNameAndActivate's null-guard — testContact
        // here is a standalone Contact (no Account), so it resolves to null and the Account
        // name-cascade is safely skipped; only the MemberStatus flip is exercised.
        loyaltyMock.memberToReturnById = [SELECT Id, MemberStatus, ContactId, Contact.AccountId FROM LoyaltyProgramMember WHERE Id = :member.Id];
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        // Account with a withBanyan membership set — compound __pc + __pr check must pass
        String fakeAccountId = '001000000000001AAA';
        String jsonAccount = '{"attributes":{"type":"Account"},"Id":"' + fakeAccountId + '",' +
            '"withBanyanMembership__pc":"' + member.Id + '",' +
            '"withBanyanMembership__pr":{"attributes":{"type":"LoyaltyProgramMember"},"Id":"' + member.Id + '"}}';
        Account accountWithMembership = (Account)JSON.deserialize(jsonAccount, Account.class);

        Auth.UserData userData = buildUserData('existing.member@example.com', 'Existing', 'Member',
            new Map<String, String>{ 'loyaltyProgramMember' => member.Id });

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        LoyaltyProgramMember result = handler.getOrEnrollMember(
            new List<Account>{ accountWithMembership }, userData, 'Member Portal', null);
        Test.stopTest();

        Assert.isNotNull(result, 'Existing member should be returned');
        Assert.areEqual('Active', result.MemberStatus, 'Returned member should be activated');
        LoyaltyProgramMember reloaded = [SELECT MemberStatus FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.areEqual('Active', reloaded.MemberStatus, 'Member should be activated in the database');
    }

    // Duplicate-member fix (2026-07-27, Weber-approved — see
    // docs/td/enrollment-member-portal-technical-design.md): a Pending Activation member found
    // via RegistrationAccountService.resolveExistingMember gets the freshly-typed name cascaded
    // onto the Account and flips to Active. Runs against the real (non-mocked)
    // RegistrationAccountService so it proves the full email-matching + cascade path.
    @isTest
    static void testGetOrEnrollMember_PendingActivationMember_NameCascadesToAccount() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Jasmine',
            LastName = 'Tan',
            PersonEmail = 'cascade.pending@example.com'
        );
        insert acct;
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = c.Id,
            ProgramId = program.Id,
            MemberStatus = 'Pending Activation',
            MembershipNumber = 'WB-CASCADE-001',
            EnrollmentDate = System.today()
        );
        insert member;

        Auth.UserData userData = buildUserData('cascade.pending@example.com', 'Jasmin', 'Tann', new Map<String, String>());

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        LoyaltyProgramMember result = handler.getOrEnrollMember(
            new List<Account>{ acct }, userData, 'Member Portal', null);
        Test.stopTest();

        Assert.areEqual(member.Id, result.Id, 'The existing Pending Activation member must be reused, not re-enrolled');
        Assert.areEqual('Active', result.MemberStatus, 'Member should be activated');

        Account reloaded = [SELECT FirstName, LastName FROM Account WHERE Id = :acct.Id];
        Assert.areEqual('Jasmin', reloaded.FirstName, 'The freshly-typed name must cascade onto the Account on activation');
        Assert.areEqual('Tann', reloaded.LastName, 'The freshly-typed name must cascade onto the Account on activation');
    }

    // An Active member's name must never be overwritten by a later registration attempt with a
    // different spelling — the existing record is authoritative.
    @isTest
    static void testGetOrEnrollMember_ActiveMember_NameNotOverwritten() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Jasmine',
            LastName = 'Tan',
            PersonEmail = 'no.cascade.active@example.com'
        );
        insert acct;
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = c.Id,
            ProgramId = program.Id,
            MemberStatus = 'Active',
            MembershipNumber = 'WB-NOCASCADE-001',
            EnrollmentDate = System.today()
        );
        insert member;

        Auth.UserData userData = buildUserData('no.cascade.active@example.com', 'Jasmin', 'Tann', new Map<String, String>());

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        LoyaltyProgramMember result = handler.getOrEnrollMember(
            new List<Account>{ acct }, userData, 'Member Portal', null);
        Test.stopTest();

        Assert.areEqual(member.Id, result.Id, 'The existing Active member must be reused');
        Assert.areEqual('Active', result.MemberStatus);

        Account reloaded = [SELECT FirstName, LastName FROM Account WHERE Id = :acct.Id];
        Assert.areEqual('Jasmine', reloaded.FirstName, 'An Active member\'s name must never be overwritten');
        Assert.areEqual('Tan', reloaded.LastName, 'An Active member\'s name must never be overwritten');
    }

    // Tier expiration is pushed to the end of the current year when a member tier exists.
    @isTest
    static void testUpdateMemberTierExpiration_UpdatesDate() {
        Contact testContact = new Contact(FirstName = 'Tier', LastName = 'Member', Email = 'tier.member@example.com');
        insert testContact;
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = testContact.Id,
            ProgramId = program.Id,
            EnrollmentDate = System.today(),
            MembershipNumber = 'WB25005678'
        );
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
            TierExpirationDate = System.today().addYears(2)
        );
        insert memberTier;

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        handler.updateMemberTierExpiration(member.Id);
        Test.stopTest();

        Date expectedEndOfYear = Date.newInstance(System.today().year() + 1, 1, 1).addDays(-1);
        LoyaltyMemberTier reloaded = [SELECT TierExpirationDate FROM LoyaltyMemberTier WHERE Id = :memberTier.Id];
        Assert.areEqual(expectedEndOfYear, reloaded.TierExpirationDate, 'Tier expiration should be set to the end of the current year');
    }

    // A VISA status-matched tier already carries its own +1-year expiration and must not be
    // re-dated to end of this year when a member activates through the Member Portal.
    // Regression test: this branch was built before the 2026-07-31 guard existed, and its
    // PROD deploy silently overwrote it — see class header history.
    @isTest
    static void testUpdateMemberTierExpiration_PreservesVisaStatusMatchDate() {
        Contact testContact = new Contact(FirstName = 'Visa', LastName = 'Member', Email = 'visa.member@example.com');
        insert testContact;
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = testContact.Id,
            ProgramId = program.Id,
            EnrollmentDate = System.today(),
            MembershipNumber = 'WB25005679'
        );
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
            Name = 'Voyager',
            APIName__c = 'WithBanyanTier3',
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 3
        );
        insert tier;
        // End of NEXT year — deliberately one year further out than the buggy end-of-this-year
        // value, so the assertion actually fails if the guard is ever removed.
        Date visaExpiration = Date.newInstance(System.today().year() + 2, 1, 1).addDays(-1);
        LoyaltyMemberTier memberTier = new LoyaltyMemberTier(
            Name = 'Voyager',
            LoyaltyMemberId = member.Id,
            LoyaltyTierId = tier.Id,
            EffectiveDate = System.today(),
            TierExpirationDate = visaExpiration,
            ReasonForChange = LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH
        );
        insert memberTier;

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        handler.updateMemberTierExpiration(member.Id);
        Test.stopTest();

        LoyaltyMemberTier reloaded = [SELECT TierExpirationDate FROM LoyaltyMemberTier WHERE Id = :memberTier.Id];
        Assert.areEqual(visaExpiration, reloaded.TierExpirationDate,
            'VISA status-matched tier expiration must not be overwritten to end of this year');
    }

    // Reproduces a PROD incident (2026-08-06): a registrant whose email matches an existing
    // Account that has never enrolled (no LoyaltyProgramMember at all — e.g. a past PMS/
    // reservation guest profile) hits the "no existing member found" branch of getOrEnrollMember,
    // which passes that Account into EnrollmentUtils.processMemberEnrollment. Runs against the
    // real (non-mocked) RegistrationAccountService/AccountSelector so it exercises the exact
    // selector query used in production, not a hand-built in-memory Account.
    @isTest
    static void testCreateUser_ExistingNonMemberAccount_EnrollsWithoutDescriptionError() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Account existingNonMember = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Kissila',
            LastName = 'Siqueira',
            PersonEmail = 'existing.nonmember@example.com'
        );
        insert existingNonMember;

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];
        Auth.UserData userData = buildUserData('existing.nonmember@example.com', 'Kissila', 'Siqueira', new Map<String, String>());

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        Assert.isNotNull(newUser, 'A user should be created for the first-time member enrollment');
        List<LoyaltyProgramMember> enrolledMembers = [SELECT Id FROM LoyaltyProgramMember WHERE ProgramId = :program.Id];
        Assert.areEqual(1, enrolledMembers.size(), 'A new LoyaltyProgramMember should be enrolled for the existing non-member account');
    }

    // Reproduces the live PROD gap (2026-08-24, confirmed via IntegrationLog__c
    // POST-Enrollment-MemberPortal): the Member Portal login page sends RegisterSource__c =
    // 'email' for ordinary registrations, not the literal 'Member Portal' string
    // EnrollmentUtils.createLoyaltyProgramMember checked for, so an unresolved RegisterProperty__c
    // ('CRO' in the live incident) still threw INVALID_FIELD even after the 2026-08-14 fix. Runs
    // the real (non-mocked) EnrollmentUtils end-to-end through createUser.
    @isTest
    static void testCreateUser_UnresolvedPropertyWithNonLiteralRegisterSource_EnrollsWithoutThrowing() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('RegisterSource__c', 'email');
        attributeMap.put('RegisterProperty__c', 'CRO');
        Auth.UserData userData = buildUserData('new.guest.cro@example.com', 'New', 'Guest', attributeMap);

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        Assert.isNotNull(newUser, 'A user should be created even when RegisterProperty__c does not resolve to a real Property__c');
        List<LoyaltyProgramMember> enrolledMembers = [
            SELECT Id, RegisterSource__c, RegisterSourceType__c, RegisterProperty__c
            FROM LoyaltyProgramMember WHERE ProgramId = :program.Id
        ];
        Assert.areEqual(1, enrolledMembers.size(), 'A new LoyaltyProgramMember should be enrolled despite the unresolved property code');
        Assert.isNull(enrolledMembers[0].RegisterProperty__c, 'RegisterProperty should stay unset when the code does not resolve');
        Assert.areEqual('Event', enrolledMembers[0].RegisterSource__c, 'RegisterSource should fall back to Event, not the raw email value');
        Assert.areEqual('CRO', enrolledMembers[0].RegisterSourceType__c, 'RegisterSourceType should carry the raw unresolved value for traceability');
    }

    // Reproduces the PROD condition behind OP_WITH_INVALID_USER_TYPE_EXCEPTION (2026-08-11/12):
    // a returning guest's Account had drifted to being owned by a portal-type User (a property
    // front office / F&B service login). Salesforce's own post-return User insert — outside
    // this method's try/catch entirely — fails when that happens, since a portal-owned Account
    // can never host another portal User. Runs against the real (non-mocked)
    // RegistrationAccountService so it exercises the actual guard end-to-end through createUser.
    @isTest
    static void testCreateUser_PortalOwnedAccount_ReassignedToInternalOwnerBeforeUserBuilt() {
        // Read the actual configured value rather than hardcoding 'Integration User' — this
        // test must stay correct even if BG changes the fallback owner declaratively via
        // System_Parameter__mdt without an Apex change. Profile.Name alone is not a safe
        // precondition either — this org has more than one active User on the Integration User
        // profile (e.g. 'Integration User WMP'). The fix must land on the specific configured
        // User, not just any Standard user.
        String fallbackOwnerName = System_Parameter__mdt.getInstance('Default').Registration_Fallback_Owner__c;
        Assert.isTrue(String.isNotBlank(fallbackOwnerName), 'This test requires Registration_Fallback_Owner__c to be configured');
        List<User> theIntegrationUser = [
            SELECT Id, Name FROM User
            WHERE Profile.Name = :fallbackOwnerName AND Name = :fallbackOwnerName AND IsActive = true
        ];
        Assert.isFalse(theIntegrationUser.isEmpty(), 'This test requires the specific configured fallback owner to exist as an active User');

        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Portal',
            LastName = 'Owned',
            PersonEmail = 'portal.owned.e2e@example.com'
        );
        insert acct;
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = c.Id,
            ProgramId = program.Id,
            MemberStatus = 'Pending Activation',
            MembershipNumber = 'WB-PORTALOWNED-001',
            EnrollmentDate = System.today()
        );
        insert member;

        // A real Employee Portal - FrontDesk Staff User — the actual profile confirmed live in
        // PROD as the owner on the affected Accounts (Customer Community Plus license,
        // UserType PowerCustomerSuccess, capable of owning records — unlike the
        // MemberPortalGuest/External-Identity profile guests self-register under, which cannot
        // own any records at all and so can't stand in for this scenario). This license
        // requires a backing Contact at insert, so a dedicated Person Account is created for
        // it — distinct from the target guest's own Account/Contact.
        Account frontDeskBackingAcct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Front',
            LastName = 'Desk',
            PersonEmail = 'front.office.owner@example.com'
        );
        insert frontDeskBackingAcct;
        Contact frontDeskBackingContact = [SELECT Id FROM Contact WHERE AccountId = :frontDeskBackingAcct.Id LIMIT 1];

        Profile frontDeskProfile = [SELECT Id FROM Profile WHERE Name = 'Employee Portal - FrontDesk Staff' LIMIT 1];
        User portalOwner = new User(
            FirstName = 'Front',
            LastName = 'Desk',
            Email = 'front.office.owner@example.com',
            Username = 'front.office.owner.user@test.com',
            Alias = 'frontdsk',
            ProfileId = frontDeskProfile.Id,
            ContactId = frontDeskBackingContact.Id,
            IsActive = true,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert portalOwner;
        update new Account(Id = acct.Id, OwnerId = portalOwner.Id);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        Auth.UserData userData = buildUserData('portal.owned.e2e@example.com', 'Portal', 'Owned', new Map<String, String>());

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        Assert.isNotNull(newUser, 'createUser should still return the built User for the platform to insert');
        Account reloaded = [SELECT OwnerId, Owner.Name, Owner.UserType FROM Account WHERE Id = :acct.Id];
        Assert.areEqual('Standard', reloaded.Owner.UserType,
            'The Account must be reassigned to an internal owner before the platform inserts the portal User');
        Assert.areEqual(theIntegrationUser[0].Id, reloaded.OwnerId,
            'Must land on the specific Integration User, not just any active User sharing that Profile');
        Assert.areNotEqual(portalOwner.Id, reloaded.OwnerId, 'The Account must no longer be owned by the portal User');
    }

    // A non-validation exception mid-registration is logged with an Error status and rethrown.
    // TriggerActivation__c's org-default record isn't visible via getInstance() in test context
    // (confirmed empirically — a real platform limitation), so ApplicationLogEventTrigger's gate
    // needs an explicit mock override to fire — same pattern used elsewhere in this codebase
    // (e.g. EmailMessageTriggerHandlerTest).
    @isTest
    static void testCreateUser_UnexpectedError_LoggedAndRethrown() {
        TriggerActivation mock = new TriggerActivation();
        mock.isRunTrigger = true;
        TriggerActivation.setInstance(mock);

        Profile p = [SELECT Id FROM Profile LIMIT 1];

        // Valid email/names pass validation; a null attributeMap then causes an NPE inside getOrEnrollMember
        String jsonUd = '{"firstName":"Broken","lastName":"Payload","email":"broken.payload@example.com","attributeMap":null}';
        Auth.UserData ud = (Auth.UserData)JSON.deserialize(jsonUd, Auth.UserData.class);

        Test.startTest();
        MemberPortalRegistrationHandler handler = new MemberPortalRegistrationHandler();
        Boolean threw = false;
        try {
            handler.createUser(p.Id, ud, null, null, null);
        } catch (Exception ex) {
            threw = true;
        }
        // logRegistrationError publishes an ApplicationLogEvent__e rather than inserting
        // directly (2026-08-10) — deliver() forces synchronous delivery within this test
        // transaction so the resulting IntegrationLog__c row is queryable below.
        Test.getEventBus().deliver();
        Test.stopTest();

        Assert.isTrue(threw, 'Unexpected exception should be rethrown');
        List<IntegrationLog__c> errorLogs = [SELECT Id FROM IntegrationLog__c WHERE HTTPStatusCode__c = 'Error'];
        Assert.areEqual(1, errorLogs.size(), 'The unexpected error should be logged with an Error status');
    }
}
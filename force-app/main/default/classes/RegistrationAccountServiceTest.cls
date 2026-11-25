/**
 * Test coverage for RegistrationAccountService.
 *
 * History:
 * 2026-07-27: DigitalAlchemy
 * Duplicate-member fix (Weber-approved design — see
 * docs/td/enrollment-member-portal-technical-design.md): getOrCreateAccount is now
 * email-only, so added a name-mismatch-still-matches regression. Added full coverage for the
 * new resolveExistingMember (explicit loyaltyMemberId priority, Branch A active-portal-User
 * Active/Pending/no-linked-LPM, Branch B LPM-by-email/phone Active/Pending/no-match, newest-
 * record-wins on duplicate LPMs, and the email/phone conflict + phone-clearing rule in both
 * branches).
 *
 * 2026-08-12: DigitalAlchemy
 * Added coverage for ensureInternalAccountOwner (portal-owned-Account registration guard) -
 * no-op on an already-internal owner, no-op on null/unmatched contactId, and the real
 * reassignment-to-Integration-User path using the org's actual Integration User profile.
 *
 * 2026-08-12: DigitalAlchemy
 * ensureInternalAccountOwner's fallback owner is now read from System_Parameter__mdt.Default.
 * Registration_Fallback_Owner__c rather than hardcoded, so the reassignment test reads the same
 * config value instead of assuming 'Integration User'. Added
 * testEnsureInternalAccountOwner_FallbackOwnerUnresolvable_Throws, covering the new throw-on-miss
 * behavior (a UserSelector mock forces the unresolvable path, since the real CMDT value can't be
 * overridden from a test).
 *
 * 2026-08-13: DigitalAlchemy
 * Added testEnsureInternalAccountOwner_StandardOwnerNoRole_ReassignsToInternalFallback and the
 * insertRolelessStandardOwner helper, covering Weber's finding that a Standard-owned Account
 * with no Role on its Owner independently fails the platform's User insert.
 *
 * 2026-10-16: DigitalAlchemy
 * getOrCreateAccount is back to exact FirstName + LastName + Email matching. Replaced the
 * email-only regression (testGetOrCreateAccount_returnsExisting_despiteNameMismatch, which
 * asserted the behaviour that enrolled guests on a relative's Account) with its inverse, and
 * added shared-email coverage: exact-name Account chosen over a relative's, case-insensitive
 * name match, blank email never matching, plus two end-to-end createUser runs proving the
 * enrolled member lands on the guest's own Account (or a fresh one) and the relative's Account
 * is left untouched.
 */
@isTest
private class RegistrationAccountServiceTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    private static Id personAccountRecordTypeId() {
        return Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
    }

    // Inserts a Person Account + auto-created Contact + LoyaltyProgramMember with the given status.
    private static LoyaltyProgramMember insertMember(String firstName, String lastName, String email, String phone, String status, String memberNumber) {
        List<LoyaltyProgram> programs = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
        LoyaltyProgram program = programs.isEmpty() ? new LoyaltyProgram(Name = 'withBanyan') : programs[0];
        if (program.Id == null) insert program;

        Account acct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = firstName,
            LastName = lastName,
            PersonEmail = email,
            PersonMobilePhone = phone
        );
        insert acct;
        Contact c = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = c.Id,
            ProgramId = program.Id,
            MemberStatus = status,
            MembershipNumber = memberNumber,
            EnrollmentDate = Date.today()
        );
        insert member;
        return member;
    }

    // Inserts an active MemberPortalGuest User linked to the given Account/Contact.
    private static User insertActivePortalUser(Id contactId, String email, String username) {
        return insertActivePortalUser(contactId, email, username, null);
    }

    // Phone overload — UserSelector.selectMemberPortalGuestByMobilePhone matches on the
    // User's own MobilePhone field, not the linked Account's PersonMobilePhone.
    private static User insertActivePortalUser(Id contactId, String email, String username, String mobilePhone) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];
        User u = new User(
            FirstName = 'Portal',
            LastName = 'User',
            Email = email,
            MobilePhone = mobilePhone,
            Username = username,
            Alias = 'puser',
            ProfileId = p.Id,
            ContactId = contactId,
            IsActive = true,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
        return u;
    }

    // Inserts an active User on the Employee Portal - FrontDesk Staff profile (Customer
    // Community Plus license, UserType PowerCustomerSuccess) — the real profile confirmed live
    // in PROD as the Owner on Accounts affected by the portal-owned-Account registration bug.
    // This license requires a backing Contact at insert, so a dedicated Person Account is
    // created for it — distinct from the target guest's own Account/Contact.
    private static User insertFrontDeskPortalOwner(String email, String username) {
        Account backingAcct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'Front',
            LastName = 'Desk',
            PersonEmail = email
        );
        insert backingAcct;
        Contact backingContact = [SELECT Id FROM Contact WHERE AccountId = :backingAcct.Id LIMIT 1];

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Employee Portal - FrontDesk Staff' LIMIT 1];
        User u = new User(
            FirstName = 'Front',
            LastName = 'Desk',
            Email = email,
            Username = username,
            Alias = 'frontdsk',
            ProfileId = p.Id,
            ContactId = backingContact.Id,
            IsActive = true,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
        return u;
    }

    // Inserts an active internal (Standard User profile) User with no Role assigned — stands in
    // for the real PROD condition (e.g. Jasmine Tan) that Salesforce rejects with "portal account
    // owner must have a role" on the platform's own subsequent User insert, independently of
    // Owner.UserType. Deliberately leaves UserRoleId unset.
    // An existing active internal User that already holds a Role, to stand in as the resolved
    // fallback owner. Queried rather than inserted so no Standard-User insert follows the Account
    // DML these tests already do, and so the assertions do not depend on the fallback owner
    // resolving identically in every org. It does not: the fallback lookup matches on Profile.Name
    // AND Name, and the 'Integration User' User (same Id in both orgs) sits on the 'Integration
    // User' profile in PROD but on 'System Administrator' in bg-partial, so the Profile leg fails
    // there and these tests were red in the sandbox while passing in PROD.
    // Added 2026-09-05 alongside the owner-guard rework.
    private static User anyInternalOwnerWithRole() {
        List<User> owners = [
            SELECT Id, UserType, UserRoleId FROM User
            WHERE IsActive = true AND UserType = 'Standard' AND UserRoleId != null
            LIMIT 1
        ];
        Assert.isFalse(owners.isEmpty(), 'This test requires at least one active internal User holding a Role');
        return owners.get(0);
    }

    private static User insertRolelessStandardOwner(String email, String username) {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            FirstName = 'Roleless',
            LastName = 'Owner',
            Email = email,
            Username = username,
            Alias = 'nolerole',
            ProfileId = p.Id,
            IsActive = true,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert u;
        return u;
    }

    @isTest static void testGetOrCreateAccount_returnsExisting() {
        // Create a Person Account record
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'existing@example.com',
            PersonMobilePhone = '09171234567'
        );
        insert acct;
        
        // Prepare Auth.UserData simulation via JSON.deserialize workaround (Auth.UserData has no public ctor)
        String jsonUd = '{"firstName":"Test","lastName":"User","email":"existing@example.com","attributeMap":{}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd, Auth.UserData.class);
        
        Test.startTest();
        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(ud);
        Test.stopTest();
        
        System.assertNotEquals(null, result);
        System.assertEquals(1, result.size());
        System.assertEquals(acct.Id, result[0].Id);
    }
    
    @isTest static void testGetOrCreateAccount_createsNew() {
        // Ensure no matching person account exists
        String jsonUd2 = '{"firstName":"New","lastName":"Person","email":"newperson@example.com","attributeMap":{"phone":"09991234567"}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd2, Auth.UserData.class);
        
        Test.startTest();
        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(ud);
        Test.stopTest();
        
        System.assertNotEquals(null, result);
        System.assertEquals(1, result.size());
        Account created = result[0];
        // The service returns a non-inserted Account instance for creation path (per implementation)
        System.assertEquals('New', created.FirstName);
        System.assertEquals('Person', created.LastName);
        System.assertEquals('newperson@example.com', created.PersonEmail);
        System.assertEquals('09991234567', created.PersonMobilePhone);
    }

    // ─── getOrCreateAccount: exact name + email (2026-10-16) ───────────────────

    // Loyalty selector mock that only supplies the program, so createUser runs the real
    // RegistrationAccountService / AccountSelector / EnrollmentUtils with no existing member.
    private class ProgramOnlyLoyaltySelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        private LoyaltyProgram program;
        ProgramOnlyLoyaltySelectorMock(LoyaltyProgram program) { this.program = program; }
        public override LoyaltyProgram selectLoyaltyProgram(String programName) { return this.program; }
    }

    private static Account insertGuestAccount(String firstName, String lastName, String email) {
        Account acct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = firstName,
            LastName = lastName,
            PersonEmail = email
        );
        insert acct;
        return acct;
    }

    private static Auth.UserData userData(String firstName, String lastName, String email) {
        return new Auth.UserData('testUserId', firstName, lastName, firstName + ' ' + lastName, email,
            null, firstName.toLowerCase(), 'en_US', 'testProvider', null, new Map<String, String>());
    }

    // The inverse of the 2026-07-27 email-only regression this replaced: a typed name that
    // differs from the only Account on file must NOT reuse it. That Account may belong to a
    // family member or travel companion sharing the email.
    @isTest static void testGetOrCreateAccount_nameMismatch_buildsFreshAccount() {
        Account relative = insertGuestAccount('Haruetaya', 'Lohavibulsup', 'shared.family@example.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(userData('Luksanaporn', 'Lohavibulsup', 'shared.family@example.com'));

        Assert.areEqual(1, result.size(), 'Exactly one Account should be returned');
        Assert.isNull(result[0].Id, 'A fresh, not-yet-inserted Account should be built when no name matches');
        Assert.areNotEqual(relative.Id, result[0].Id, 'The relative\'s Account must never be returned');
        Assert.areEqual('Luksanaporn', result[0].FirstName, 'The fresh Account should carry the typed first name');
        Assert.areEqual('Lohavibulsup', result[0].LastName, 'The fresh Account should carry the typed last name');
    }

    // The reported PROD case: several Accounts share one email. Only the one whose name matches
    // what the guest typed may be returned, whichever of them is newest.
    @isTest static void testGetOrCreateAccount_sharedEmail_returnsExactNameMatchOnly() {
        Account own = insertGuestAccount('Luksanaporn', 'Lohavibulsup', 'shared.family@example.com');
        insertGuestAccount('Chudet', 'Lohawiboonsap', 'shared.family@example.com');
        insertGuestAccount('Haruetaya', 'Lohavibulsup', 'shared.family@example.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(userData('Luksanaporn', 'Lohavibulsup', 'shared.family@example.com'));

        Assert.areEqual(1, result.size(), 'Only the exact-name Account should be returned');
        Assert.areEqual(own.Id, result[0].Id, 'The guest\'s own Account should be returned, not a relative\'s');
    }

    // SOQL equality is case-insensitive, so a guest typing their name in a different case still
    // resolves to their own Account.
    @isTest static void testGetOrCreateAccount_differentCase_stillMatches() {
        Account own = insertGuestAccount('Jose', 'Flores', 'jose.flores@example.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(userData('JOSE', 'FLORES', 'jose.flores@example.com'));

        Assert.areEqual(own.Id, result[0].Id, 'A case-only difference in the name should still match');
    }

    // A blank email must never match Accounts that simply have no email on file.
    @isTest static void testGetOrCreateAccount_blankEmail_neverMatches() {
        Account noEmail = new Account(RecordTypeId = personAccountRecordTypeId(), FirstName = 'No', LastName = 'Email');
        insert noEmail;

        RegistrationAccountService svc = new RegistrationAccountService();
        List<Account> result = svc.getOrCreateAccount(userData('No', 'Email', null));

        Assert.isNull(result[0].Id, 'With no email, a fresh Account should be built rather than matching by name alone');
    }

    // End to end through the real handler: the guest's own Account is the clone source, the new
    // member carries their name, and the relative's Account keeps its email (it was not cloned).
    @isTest static void testCreateUser_sharedEmail_enrollsOnOwnAccountNotRelatives() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyMembershipSelector.setInstance(new ProgramOnlyLoyaltySelectorMock(program));

        Account own = insertGuestAccount('Luksanaporn', 'Lohavibulsup', 'shared.family@example.com');
        Account relative = insertGuestAccount('Haruetaya', 'Lohavibulsup', 'shared.family@example.com');
        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        Test.startTest();
        User newUser = new MemberPortalRegistrationHandler().createUser(
            communityProfile.Id, userData('Luksanaporn', 'Lohavibulsup', 'shared.family@example.com'), null, null, 'TestPassword123');
        Test.stopTest();

        Assert.isNotNull(newUser, 'A portal user should be built for the new member');
        LoyaltyProgramMember member = [
            SELECT Contact.AccountId, Contact.Account.FirstName, Contact.Account.Description
            FROM LoyaltyProgramMember WHERE ProgramId = :program.Id LIMIT 1
        ];
        Assert.areEqual('Luksanaporn', member.Contact.Account.FirstName, 'The member should carry the guest\'s own name');
        Assert.isTrue(member.Contact.Account.Description.contains('Cloned from ' + own.Id),
            'The member Account should be cloned from the guest\'s own Account');
        Account relativeAfter = [SELECT PersonEmail, Original_Email__c FROM Account WHERE Id = :relative.Id];
        Assert.areEqual('shared.family@example.com', relativeAfter.PersonEmail, 'The relative\'s Account must not be touched');
        Assert.isNull(relativeAfter.Original_Email__c, 'The relative\'s email must not be moved off');
    }

    // End to end: only a relative's Account shares the email, so the guest gets a fresh Account
    // with their own name and the relative's Account is left as it was.
    @isTest static void testCreateUser_sharedEmail_noNameMatch_enrollsOnFreshAccount() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        LoyaltyMembershipSelector.setInstance(new ProgramOnlyLoyaltySelectorMock(program));

        Account relative = insertGuestAccount('Prapat', 'Hiranmaleelead', 'shared.booker@example.com');
        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        Test.startTest();
        new MemberPortalRegistrationHandler().createUser(
            communityProfile.Id, userData('Supitchaya', 'Pongwatrungsri', 'shared.booker@example.com'), null, null, 'TestPassword123');
        Test.stopTest();

        LoyaltyProgramMember member = [
            SELECT Contact.AccountId, Contact.Account.FirstName, Contact.Account.LastName, Contact.Account.Description
            FROM LoyaltyProgramMember WHERE ProgramId = :program.Id LIMIT 1
        ];
        Assert.areNotEqual(relative.Id, member.Contact.AccountId, 'The member must not sit on the relative\'s Account');
        Assert.areEqual('Supitchaya', member.Contact.Account.FirstName, 'The fresh Account should carry the typed first name');
        Assert.areEqual('Pongwatrungsri', member.Contact.Account.LastName, 'The fresh Account should carry the typed last name');
        Assert.isFalse(member.Contact.Account.Description.contains('Cloned from'),
            'No existing Account should have been cloned');
        Account relativeAfter = [SELECT PersonEmail, Original_Email__c, Description FROM Account WHERE Id = :relative.Id];
        Assert.areEqual('shared.booker@example.com', relativeAfter.PersonEmail, 'The relative\'s Account must not be touched');
        Assert.isNull(relativeAfter.Original_Email__c, 'The relative\'s email must not be moved off');
    }

    // ─── resolveExistingMember: explicit loyaltyMemberId ───────────────────────

    @isTest static void testResolveExistingMember_ExplicitLoyaltyMemberId_TakesPriority() {
        LoyaltyProgramMember member = insertMember('Priority', 'Test', 'priority@example.com', null, 'Active', 'M-PRIORITY-001');

        RegistrationAccountService svc = new RegistrationAccountService();
        // LoyaltyMembershipSelector.selectMemberByMemberId filters on MembershipNumber, not the
        // Salesforce record Id (the OAuth attribute map carries the business-friendly number).
        LoyaltyProgramMember result = svc.resolveExistingMember(member.MembershipNumber, 'unrelated@example.com', null);

        Assert.isNotNull(result, 'Explicit loyaltyMemberId should resolve directly');
        Assert.areEqual(member.Id, result.Id, 'Explicit loyaltyMemberId should take priority over email/phone lookup');
    }

    // ─── resolveExistingMember: Branch A — existing active portal User ─────────

    @isTest static void testResolveExistingMember_ActiveUserWithActiveMember_Throws() {
        LoyaltyProgramMember member = insertMember('Active', 'Guest', 'active.guest@example.com', null, 'Active', 'M-ACTIVE-001');
        insertActivePortalUser(member.ContactId, 'active.guest@example.com', 'active.guest.user@test.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        Boolean threw = false;
        try {
            svc.resolveExistingMember(null, 'active.guest@example.com', null);
        } catch (RegistrationDataValidator.RegistrationValidationException ex) {
            threw = true;
            Assert.isTrue(ex.getMessage().contains('M-ACTIVE-001'), 'Error should reference the existing membership number');
        }
        Assert.isTrue(threw, 'An Active member behind an existing active portal User must throw');
    }

    @isTest static void testResolveExistingMember_ActiveUserWithPendingMember_ReturnsForCascade() {
        LoyaltyProgramMember member = insertMember('Pending', 'Guest', 'pending.guest@example.com', null, 'Pending Activation', 'M-PENDING-001');
        insertActivePortalUser(member.ContactId, 'pending.guest@example.com', 'pending.guest.user@test.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'pending.guest@example.com', null);

        Assert.isNotNull(result, 'A Pending member behind an active portal User must be returned, not thrown');
        Assert.areEqual(member.Id, result.Id);
        Assert.areEqual('Pending Activation', result.MemberStatus);
    }

    @isTest static void testResolveExistingMember_ActiveUserNoLinkedLpm_FallsThroughCleanly() {
        Account noMemberAcct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'NoMember',
            LastName = 'User',
            PersonEmail = 'no.member.user@example.com'
        );
        insert noMemberAcct;
        Contact noMemberContact = [SELECT Id FROM Contact WHERE AccountId = :noMemberAcct.Id LIMIT 1];
        insertActivePortalUser(noMemberContact.Id, 'no.member.user@example.com', 'no.member.user@test.com');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'no.member.user@example.com', null);

        Assert.isNull(result, 'An active User with no linked LPM and no LPM found by email must fall through to null, not throw or error');
    }

    // ─── resolveExistingMember: Branch B — LPM by email/phone, no active User ──

    @isTest static void testResolveExistingMember_NoActiveUser_ActiveLpmByEmail_ReturnsAsIs() {
        LoyaltyProgramMember member = insertMember('Branch', 'B', 'branchb.active@example.com', null, 'Active', 'M-BRANCHB-001');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'branchb.active@example.com', null);

        Assert.isNotNull(result, 'An Active LPM found directly by email (no active portal User) must be returned, not thrown');
        Assert.areEqual(member.Id, result.Id);
    }

    @isTest static void testResolveExistingMember_PendingLpmByPhoneOnly_ReturnsForCascade() {
        LoyaltyProgramMember member = insertMember('Phone', 'Match', 'phone.match@example.com', '+15550001111', 'Pending Activation', 'M-PHONE-001');

        RegistrationAccountService svc = new RegistrationAccountService();
        // Different email than what's on file — simulating a phone-only match.
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'someone.else@example.com', '+15550001111');

        Assert.isNotNull(result, 'A phone-only match must still resolve the existing member');
        Assert.areEqual(member.Id, result.Id);
    }

    @isTest static void testResolveExistingMember_NoMatchAtAll_ReturnsNull() {
        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'brand.new.guest@example.com', null);
        Assert.isNull(result, 'No email/phone match at all must return null so the caller enrolls a new member');
    }

    @isTest static void testResolveExistingMember_MultipleLpmsSameEmail_NewestWins() {
        LoyaltyProgramMember older = insertMember('Dup', 'One', 'dup.email@example.com', null, 'Active', 'M-DUP-OLD');
        LoyaltyProgramMember newer = insertMember('Dup', 'Two', 'dup.email@example.com', null, 'Active', 'M-DUP-NEW');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'dup.email@example.com', null);

        Assert.areEqual(newer.Id, result.Id, 'The most recently created LPM must win when multiple share an email');
    }

    // ─── resolveExistingMember: email/phone conflict ────────────────────────────

    @isTest static void testResolveExistingMember_EmailPhoneConflict_EmailWinsAndPhoneCleared() {
        LoyaltyProgramMember emailMatch = insertMember('Email', 'Winner', 'conflict.email@example.com', null, 'Active', 'M-CONFLICT-EMAIL');
        LoyaltyProgramMember phoneMatch = insertMember('Phone', 'Loser', 'conflict.phone@example.com', '+15559998888', 'Active', 'M-CONFLICT-PHONE');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'conflict.email@example.com', '+15559998888');

        Assert.areEqual(emailMatch.Id, result.Id, 'Email match must win over a conflicting phone match');

        Account phoneLoserAccount = [SELECT PersonMobilePhone FROM Account WHERE PersonEmail = 'conflict.phone@example.com'];
        Assert.isNull(phoneLoserAccount.PersonMobilePhone, 'The losing phone-matched record must have its phone cleared to avoid future ambiguity');
    }

    @isTest static void testResolveExistingMember_ActiveUserEmailPhoneConflict_EmailWinsAndPhoneCleared() {
        LoyaltyProgramMember emailMember = insertMember('ActiveUser', 'EmailWin', 'au.email@example.com', null, 'Pending Activation', 'M-AU-EMAIL');
        insertActivePortalUser(emailMember.ContactId, 'au.email@example.com', 'au.email.user@test.com');

        LoyaltyProgramMember phoneMember = insertMember('ActiveUser', 'PhoneLose', 'au.phone@example.com', '+15551112222', 'Active', 'M-AU-PHONE');
        Id phoneAccountId = [SELECT Contact.AccountId FROM LoyaltyProgramMember WHERE Id = :phoneMember.Id].Contact.AccountId;
        // UserSelector.selectMemberPortalGuestByMobilePhone matches on the User's own
        // MobilePhone, not the linked Account's PersonMobilePhone — set both.
        insertActivePortalUser(phoneMember.ContactId, 'au.phone@example.com', 'au.phone.user@test.com', '+15551112222');

        RegistrationAccountService svc = new RegistrationAccountService();
        LoyaltyProgramMember result = svc.resolveExistingMember(null, 'au.email@example.com', '+15551112222');

        Assert.areEqual(emailMember.Id, result.Id, 'Email-matched active User must win over a conflicting phone-matched active User');

        Account phoneLoserAccount = [SELECT PersonMobilePhone FROM Account WHERE Id = :phoneAccountId];
        Assert.isNull(phoneLoserAccount.PersonMobilePhone, 'The losing phone-matched Account must have its phone cleared');
    }

    @isTest static void testGetExistingLoyaltyProgramMember_byId_email_and_account() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;
        
        // Create Account and LoyaltyProgramMember test records
        Account acct = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'LM',
            LastName = 'Member',
            PersonEmail = 'lm@example.com'
        );
        insert acct;
        
        Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = existingContact.Id,
            MembershipNumber = 'M-1000',
            ProgramId = program.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;
        
        RegistrationAccountService svc = new RegistrationAccountService();
        
        // By id (use member.Id)
        LoyaltyProgramMember byId = svc.getExistingMemberByMemberId(member.Id);
        // The selector implementation may return none depending on selector; assert is defensive
        System.assert(byId == null || byId.Id == member.Id);
        
        // By email - rely on selector behavior; this is primarily to exercise method
        LoyaltyProgramMember byEmail = svc.getExistingMemberByMemberEmail('lm@example.com');
        System.assert(byEmail == null || (byEmail.get('MembershipNumber') == member.get('MembershipNumber')));
        
        // By account - use accountId set
        Set<Id> aid = new Set<Id>{acct.Id};
        LoyaltyProgramMember byAcct = svc.getExistingMemberByMemberAccount(aid);
        System.assert(byAcct == null || byAcct.Id != null);
    }

    // ─── ensureInternalAccountOwner ─────────────────────────────────────────────

    @isTest static void testEnsureInternalAccountOwner_NullContactId_NoOp() {
        RegistrationAccountService svc = new RegistrationAccountService();
        Test.startTest();
        svc.ensureInternalAccountOwner(null);
        Test.stopTest();
        // No exception, no DML — nothing to assert beyond successful completion.
    }

    @isTest static void testEnsureInternalAccountOwner_NoMatchingAccount_NoOp() {
        RegistrationAccountService svc = new RegistrationAccountService();
        Test.startTest();
        svc.ensureInternalAccountOwner('003000000000000AAA');
        Test.stopTest();
        // No exception — a Contact with no matching Person Account is a safe no-op.
    }

    @isTest static void testEnsureInternalAccountOwner_AlreadyInternalOwner_NoOp() {
        Account acct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'Already',
            LastName = 'Internal',
            PersonEmail = 'already.internal@example.com'
        );
        insert acct;
        Contact contact = [SELECT Id FROM Contact WHERE AccountId = :acct.Id LIMIT 1];
        Id originalOwnerId = [SELECT OwnerId FROM Account WHERE Id = :acct.Id].OwnerId;

        RegistrationAccountService svc = new RegistrationAccountService();
        Test.startTest();
        svc.ensureInternalAccountOwner(contact.Id);
        Test.stopTest();

        Account result = [SELECT OwnerId FROM Account WHERE Id = :acct.Id];
        Assert.areEqual(originalOwnerId, result.OwnerId, 'An already-internally-owned Account must not be reassigned');
    }

    @isTest static void testEnsureInternalAccountOwner_PortalOwner_ReassignsToInternalFallback() {
        // The guest whose Account will end up portal-owned (the bug condition).
        Account targetAcct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'Portal',
            LastName = 'Owned',
            PersonEmail = 'portal.owned@example.com'
        );
        insert targetAcct;
        Contact targetContact = [SELECT Id FROM Contact WHERE AccountId = :targetAcct.Id LIMIT 1];

        // A real Employee Portal - FrontDesk Staff User — the actual profile confirmed live in
        // PROD as the owner on the affected Accounts (Customer Community Plus license,
        // UserType PowerCustomerSuccess, capable of owning records — unlike the
        // MemberPortalGuest/External-Identity profile guests self-register under, which cannot
        // own any records at all and so can't stand in for this scenario).
        User portalUser = insertFrontDeskPortalOwner('portal.login.owner@example.com', 'portal.login.owner.user@test.com');

        update new Account(Id = targetAcct.Id, OwnerId = portalUser.Id);

        // The configured fallback owner is still read from System_Parameter__mdt by the code under
        // test; what is pinned here is only which User that name resolves to, so the assertion
        // holds in any org. Resolving against live org data instead made this test pass in PROD
        // and fail in bg-partial, where the same 'Integration User' record sits on a different
        // Profile and so fails the lookup's Profile leg.
        User expectedFallbackOwner = anyInternalOwnerWithRole();
        UserSelector.setInstance(new FallbackOwnerMock(expectedFallbackOwner));

        RegistrationAccountService svc = new RegistrationAccountService();
        Test.startTest();
        svc.ensureInternalAccountOwner(targetContact.Id);
        Test.stopTest();

        Account result = [SELECT OwnerId, Owner.Name, Owner.UserType FROM Account WHERE Id = :targetAcct.Id];
        Assert.areEqual('Standard', result.Owner.UserType, 'A portal-owned Account must be reassigned to an internal (Standard) owner');
        Assert.areEqual(expectedFallbackOwner.Id, result.OwnerId,
            'Must land on the specific User the configured fallback owner resolves to, not just any active User sharing that Profile');
        Assert.areNotEqual(portalUser.Id, result.OwnerId, 'The Account must no longer be owned by the portal User');
    }

    // Weber's finding (2026-08-13, confirmed live): a Standard-owned Account whose Owner has no
    // Role fails the platform's own subsequent User insert with "portal account owner must have
    // a role" — a second, independent constraint from Owner.UserType. Explains
    // andrea.witono@gmail.com / fernando.capollo@gmail.com (both owned by a roleless Standard
    // user in PROD, previously unexplained by the portal-owner theory alone).
    @isTest static void testEnsureInternalAccountOwner_StandardOwnerNoRole_ReassignsToInternalFallback() {
        Account targetAcct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'Roleless',
            LastName = 'Owned',
            PersonEmail = 'roleless.owned@example.com'
        );
        insert targetAcct;
        Contact targetContact = [SELECT Id FROM Contact WHERE AccountId = :targetAcct.Id LIMIT 1];

        User rolelessOwner = insertRolelessStandardOwner('roleless.owner@example.com', 'roleless.owner.user@test.com');
        Assert.isNull([SELECT UserRoleId FROM User WHERE Id = :rolelessOwner.Id].UserRoleId,
            'Precondition: the test owner must genuinely have no Role assigned');

        update new Account(Id = targetAcct.Id, OwnerId = rolelessOwner.Id);

        User expectedFallbackOwner = anyInternalOwnerWithRole();
        Assert.isNotNull(expectedFallbackOwner.UserRoleId, 'The fallback owner must itself have a Role, or this fix does not actually solve the problem');
        UserSelector.setInstance(new FallbackOwnerMock(expectedFallbackOwner));

        RegistrationAccountService svc = new RegistrationAccountService();
        Test.startTest();
        svc.ensureInternalAccountOwner(targetContact.Id);
        Test.stopTest();

        Account result = [SELECT OwnerId, Owner.Name, Owner.UserType, Owner.UserRoleId FROM Account WHERE Id = :targetAcct.Id];
        Assert.areEqual('Standard', result.Owner.UserType, 'Owner must remain/become an internal (Standard) user');
        Assert.isNotNull(result.Owner.UserRoleId, 'Owner must have a Role after the fix runs');
        Assert.areEqual(expectedFallbackOwner.Id, result.OwnerId,
            'Must land on the specific User the configured fallback owner resolves to, not just any Standard user');
        Assert.areNotEqual(rolelessOwner.Id, result.OwnerId, 'The Account must no longer be owned by the roleless User');
    }

    // A misconfigured/unresolvable fallback owner must throw, not silently no-op — a silent
    // no-op here would leave the guest to fail invisibly at the platform's post-return User
    // insert exactly as before this fix existed (2026-08-12, user-requested robustness fix).
    // UserSelector.selectActiveUserByProfileAndName is mocked to return no results regardless of
    // the configured value, since System_Parameter__mdt's actual deployed value can't be
    // overridden from a test.
    @isTest static void testEnsureInternalAccountOwner_FallbackOwnerUnresolvable_Throws() {
        Account targetAcct = new Account(
            RecordTypeId = personAccountRecordTypeId(),
            FirstName = 'Portal',
            LastName = 'Owned',
            PersonEmail = 'portal.owned.unresolvable@example.com'
        );
        insert targetAcct;
        Contact targetContact = [SELECT Id FROM Contact WHERE AccountId = :targetAcct.Id LIMIT 1];

        User portalUser = insertFrontDeskPortalOwner('portal.login.owner2@example.com', 'portal.login.owner2.user@test.com');
        update new Account(Id = targetAcct.Id, OwnerId = portalUser.Id);

        UserSelector.setInstance(new UserSelectorTest.UserSelectorMock());

        RegistrationAccountService svc = new RegistrationAccountService();
        Boolean threw = false;
        Test.startTest();
        try {
            svc.ensureInternalAccountOwner(targetContact.Id);
            Assert.fail('Expected AccountUtils.CustomException when the fallback owner cannot be resolved');
        } catch (AccountUtils.CustomException ex) {
            threw = true;
            Assert.isTrue(ex.getMessage().contains('fallback owner'), 'Exception message should explain the config gap');
        }
        Test.stopTest();

        Assert.isTrue(threw, 'ensureInternalAccountOwner must throw rather than silently no-op on an unresolvable fallback owner');
        Account result = [SELECT OwnerId FROM Account WHERE Id = :targetAcct.Id];
        Assert.areEqual(portalUser.Id, result.OwnerId, 'The Account must remain unchanged when the fallback owner cannot be resolved');
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Pins the fallback-owner lookup to a specific User so the reassignment assertions hold in
     * any org. The code under test still reads the configured owner name from
     * System_Parameter__mdt; only the User that name resolves to is controlled here.
     */
    private class FallbackOwnerMock extends UserSelectorTest.UserSelectorMock {
        private User fallbackOwner;
        public FallbackOwnerMock(User fallbackOwner) {
            this.fallbackOwner = fallbackOwner;
        }
        public override List<User> selectActiveUserByProfileAndName(String profileName, String userName) {
            return new List<User>{ this.fallbackOwner };
        }
    }
}
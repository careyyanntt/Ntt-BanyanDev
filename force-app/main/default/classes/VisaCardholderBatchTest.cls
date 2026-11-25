/**
 * Test coverage for VisaCardholderBatch.
 * Covers item categorisation (existing member), enrollment success/failure paths,
 * and the finish() count/status rollup.
 *
 * Pattern mirrors EnrollmentUtilsTest:
 * - LoyaltyMembershipSelectorMock is injected before any test that invokes
 *   EnrollmentUtils.processMemberEnrollment so the LoyaltyProgram is resolvable.
 * - Existing-member tests use MockAccountSelector with JSON-deserialized membership
 *   fields to populate the read-only withBanyanMembership__pr relationship.
 * - The failure-path test intentionally omits the LoyaltyMembershipSelector mock;
 *   without a LoyaltyProgram the enrollment throws, the batch catch block fires,
 *   and finish() sets STATUS_COMPLETE_WITH_ERRORS.
 *
 * Note: Email__c is a required field on VisaBatchUploadLineItem__c so the
 * blank-email branch in execute() cannot be triggered via a real DB insert.
 * That guard exists as defensive code for hypothetical data-quality issues.
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-06-25: DigitalAlchemy
 * Added VoucherSelectorTest mock stubs for selectVoucherDefinitionByName /
 * countIssuedByDefinitionId.
 *
 * 2026-07-03: DigitalAlchemy
 * Cap is now a monitoring threshold only (no Cap Reached gating to test).
 * Enrollment tests extended to cover CompStayEligible__c stamping from the
 * line item's IsEligibleForCompStay__c flag.
 *
 * 2026-07-10: DigitalAlchemy
 * BG demo feedback rework: existing-member tests now insert a REAL LoyaltyProgramMember
 * (the batch stamps LoyaltyMember__c and updates the member's Tag/comp-stay state, so a
 * fake mock Id would fail lookup validation). New assertions: RegisterSource = 'Partner',
 * Tag__c + TagExpiryDate__c stamping on new and existing members, comp-stay stamping on
 * existing members, and the finish() comp-night voucher audit fields.
 *
 * 2026-07-13: DigitalAlchemy
 * Added testBatch_ExistingNonMemberAccount_IsClonedAndEnrolled — regression for the
 * SObjectException on Account.Description when enrolling an existing non-member account
 * (clone path fed by the narrow selectPersonAccountsByEmails row).
 *
 * 2026-07-14: DigitalAlchemy
 * Existing-member rework per BG: inactive/cancelled/suspended existing members are
 * skipped (Inactive Member line status, no tag/comp-stay, VOUCHER_NOTE_MEMBER_INACTIVE
 * audit); existing VIPB members at Tier 1 get the fast-track flag (Tier 2+ do not).
 * buildMockMemberAccount/insertMember gained MemberStatus overloads;
 * LoyaltyMembershipSelectorMock gained injectable tiersToReturn.
 *
 * 2026-07-15: DigitalAlchemy
 * MockAccountSelector stubs for the new IAccountSelector methods (selectMemberAccount,
 * selectMemberByFullNameAndPhone, selectContactPointPhoneWithFullName) added by the
 * guest-matching rework.
 *
 * 2026-07-15: DigitalAlchemy
 * BG tier-calculation spec: fast-track expiry assertions re-pointed at
 * FAST_TRACK_FLOOR_DATE (31 Aug 2027, was tagging + 1 year) and added
 * testBuildTierEvalScopes_WrapsAccountsAsRealTimeScopes for the import-time
 * VIPB Tier-2 evaluation candidate builder.
 *
 * 2026-07-15: DigitalAlchemy
 * Registration-history tracking per BG: existing-member test asserts the Last* stamp
 * (LastRegisterSource = Partner, LastRegisterSourceType = Visa, LastRegisterDate = today)
 * with RegisterSourceType untouched; new-enrollment test asserts RegisterSourceType = Visa,
 * Enroll_Method = Email default, and no Last* stamping on first-time enrollment.
 *
 * 2026-07-22: DigitalAlchemy
 * Duplicate-member fix (docs/rca/visa-batch-duplicate-member-multi-account-rca.md):
 * MockAccountSelector/buildMockMemberAccount now work in terms of
 * Map<String, List<Account>> to match AccountSelector.selectPersonAccountsByEmails'
 * new grouped return shape; buildMockMemberAccount and buildItem gained
 * FirstName/LastName-aware overloads. Added
 * testBatch_ExistingMemberWithMultipleAccountsSharingEmail_NotReEnrolled, which runs
 * against the real AccountSelectorImpl (no mock) to prove the fix. Revised same day
 * (Weber-approved) to email-only matching (no name check) — added
 * testBatch_ExistingMember_NameMismatch_StillMatchedByEmail to prove a Visa file name
 * differing from the record on file neither creates a duplicate member nor overwrites
 * the existing member's name.
 *
 * 2026-07-24: DigitalAlchemy
 * Added testBatch_SuppressAlert_SkipsExistingMemberEmail_ButStillCompletes for the new
 * suppressAlert constructor overload (split-and-suffix consolidated-file upload).
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: removed testBatch_SuppressAlert_SkipsExistingMemberEmail_
 * ButStillCompletes (the suppressAlert overload it covered no longer exists) and replaced
 * it with testBatch_Finish_CompletesNormally_NoSuppressOption, proving finish() still
 * completes cleanly now that the suppressAlert guard is gone. Added testIsVipB_TypeBranching and
 * testTagValueFor_MatchesCardholderType for the new per-item helpers, and
 * testBatch_MixedTypeUpload_BranchesPerItemNotPerUpload — the key regression proving one
 * upload with both cardholder types tags/fast-tracks each row by its OWN CardholderType__c
 * instead of the old single upload-level flag.
 *
 * 2026-08-20: DigitalAlchemy
 * Added testQueryIssuedCountStatic_ReturnsCountByCodePrefix_RegardlessOfDriftedName —
 * regression test for the VoucherDefinition Name-drift bug (bg-prod/bg-full's live Name
 * values were renamed via Setup UI on 2026-08-03, silently zeroing out the CSV upload
 * cap counters and voucher audit stamp). Inserts a VoucherDefinition whose Name
 * deliberately does not match either VISA constant, proving the CodePrefix-based lookup
 * still finds it — no test previously created a real VoucherDefinition/Voucher pair for
 * this method, which is why the Name-based bug shipped without any test catching it.
 *
 * 2026-08-20: DigitalAlchemy (same day, second fix)
 * Added testIsVipB_RecognizesLegacyLongFormType and
 * testQueryIssuedCountStatic_RecognizesLegacyLongFormType — every existing
 * VisaBatchUploadLineItem__c in every org still carries the pre-2026-08-03 long-form
 * CardholderType__c, and every prior test only ever inserted the current short-code
 * constant, so the legacy-value misclassification (falls through to VIPB) shipped
 * undetected. Both methods now go through VisaBatchUploadConstants.isVipA().
 *
 * 2026-10-22: DigitalAlchemy
 * Non-member Account reuse is now name-matched (exact, case-insensitive). The clone-path
 * regression test now gives the line item the Account's own name (it previously relied on
 * email-only reuse of a differently named Account). Added: a relative's Account sharing the
 * email is not cloned and a fresh Account is built from the file; the cardholder's own
 * Account is cloned even when a newer relative's Account shares the email; a case-only
 * difference still matches; a middle-name variant does not (the accepted exact-match
 * trade-off); and a stale per-email choice from an earlier line is never applied to a later
 * line for the same email.
 *
 */
@isTest
public class VisaCardholderBatchTest {

    // ─── Setup ───────────────────────────────────────────────────────────────

    @TestSetup
    static void setup() {
        insert new VisaBatchUpload__c(
            BatchReference__c = 'TEST-VISA-001',
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
    }

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUpload__c getUpload() {
        return [SELECT Id, Status__c, VoucherType__c FROM VisaBatchUpload__c LIMIT 1];
    }

    static VisaBatchUploadLineItem__c buildItem(Id uploadId, String email) {
        return buildItem(uploadId, email, 'Test', 'User');
    }

    // Overload for tests that care about the line item's FirstName__c/LastName__c —
    // existing-member matching is email-only (2026-07-22, Weber-approved), but the name-mismatch
    // regression test below needs to set a name that deliberately differs from the Account.
    // Non-member Account reuse IS name-matched (2026-10-22), so those tests set names on purpose.
    static VisaBatchUploadLineItem__c buildItem(Id uploadId, String email, String firstName, String lastName) {
        return new VisaBatchUploadLineItem__c(
            VisaBatchUpload__c = uploadId,
            BatchReference__c  = 'TEST-VISA-001',
            Email__c           = email,
            FirstName__c       = firstName,
            LastName__c        = lastName,
            CardholderType__c  = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            Status__c          = VisaBatchUploadConstants.LINE_STATUS_PENDING
        );
    }

    static Account insertPersonAccount(String firstName, String lastName, String email) {
        Id rtId = Schema.SObjectType.Account
            .getRecordTypeInfosByDeveloperName()
            .get('PersonAccount')
            .getRecordTypeId();
        Account pa = new Account(
            RecordTypeId = rtId,
            FirstName    = firstName,
            LastName     = lastName,
            PersonEmail  = email
        );
        insert pa;
        return pa;
    }

    // Inserts a real LoyaltyProgramMember for the given PersonAccount — the batch now
    // stamps LoyaltyMember__c on existing-member line items and updates the member's
    // Tag / comp-stay state, so a fake mock Id would fail lookup validation.
    static LoyaltyProgramMember insertMember(Account pa, String memberNumber) {
        return insertMember(pa, memberNumber, 'Active');
    }

    // MemberStatus overload — the inactive-member skip tests need Inactive/Cancelled/Suspended members.
    static LoyaltyProgramMember insertMember(Account pa, String memberNumber, String memberStatus) {
        List<LoyaltyProgram> programs = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
        LoyaltyProgram program = programs.isEmpty() ? new LoyaltyProgram(Name = 'withBanyan') : programs[0];
        if (program.Id == null) insert program;
        Account withContact = [SELECT PersonContactId FROM Account WHERE Id = :pa.Id];
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId        = program.Id,
            ContactId        = withContact.PersonContactId,
            MembershipNumber = memberNumber,
            MemberStatus     = memberStatus,
            EnrollmentDate   = Date.today()
        );
        insert member;
        return member;
    }

    static Account buildMockMemberAccount(Id accountId, String email, String memberNumber, Id memberId) {
        return buildMockMemberAccount(accountId, email, memberNumber, memberId, 'Active');
    }

    // MemberStatus overload — the batch reads withBanyanMembership__pr.MemberStatus to
    // decide the inactive-member skip (per BG 2026-07-14).
    static Account buildMockMemberAccount(Id accountId, String email, String memberNumber, Id memberId, String memberStatus) {
        return buildMockMemberAccount(accountId, email, memberNumber, memberId, memberStatus, 'Test', 'User');
    }

    // FirstName/LastName overload — matching is email-only (2026-07-22, Weber-approved),
    // but names are still populated so mocks resemble real Account data.
    static Account buildMockMemberAccount(Id accountId, String email, String memberNumber, Id memberId, String memberStatus, String firstName, String lastName) {
        return (Account) JSON.deserialize(
            '{"attributes":{"type":"Account"},' +
            '"Id":"' + accountId + '",' +
            '"PersonEmail":"' + email + '",' +
            '"FirstName":"' + firstName + '",' +
            '"LastName":"' + lastName + '",' +
            '"withBanyanMembership__pc":"' + memberId + '",' +
            '"withBanyanMembership__pr":{"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"MemberStatus":"' + memberStatus + '",' +
            '"MembershipNumber":"' + memberNumber + '"}}',
            Account.class
        );
    }

    // Builds an in-memory LoyaltyMemberTier with its LoyaltyTier.SequenceNumber parent
    // field populated — injected via LoyaltyMembershipSelectorMock.tiersToReturn for
    // the VIPB Tier-1 fast-track tests.
    static LoyaltyMemberTier buildMockMemberTier(Id memberId, Integer sequenceNumber) {
        return (LoyaltyMemberTier) JSON.deserialize(
            '{"attributes":{"type":"LoyaltyMemberTier"},' +
            '"LoyaltyMemberId":"' + memberId + '",' +
            '"LoyaltyTier":{"attributes":{"type":"LoyaltyTier"},"SequenceNumber":' + sequenceNumber + '}}',
            LoyaltyMemberTier.class
        );
    }

    // ─── Tests ───────────────────────────────────────────────────────────────

    @isTest
    static void testQueryIssuedCountStatic_AlwaysZero() {
        Assert.areEqual(0, VisaCardholderBatch.queryIssuedCountStatic(VisaBatchUploadConstants.TYPE_VISA_VIP_A), 'VIPA placeholder should return 0');
        Assert.areEqual(0, VisaCardholderBatch.queryIssuedCountStatic(VisaBatchUploadConstants.TYPE_VISA_VIP_B), 'VIPB placeholder should return 0');
    }

    // Regression for the 2026-08-20 Name-drift fix: VoucherDefinition.Name is deliberately
    // set to a value that matches NEITHER VISA constant (mirroring the live bg-prod/bg-full
    // drift caused by an out-of-band Setup UI rename on 2026-08-03) — the lookup must still
    // resolve because it now keys off CodePrefix, which is stamped into every issued
    // VoucherCode and never drifts between orgs.
    @isTest
    static void testQueryIssuedCountStatic_ReturnsCountByCodePrefix_RegardlessOfDriftedName() {
        Account pa = insertPersonAccount('Cap', 'Counter', 'cap.counter.visa@test.com');
        LoyaltyProgramMember member = insertMember(pa, 'WB-CAP-001');

        VoucherDefinition vipaDef = new VoucherDefinition(
            Name                    = 'One-Night Stay for Visa Infinite Private & Privilege',
            CodePrefix              = VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA,
            CodeSuffix              = '',
            AutogeneratedCodeLength = 9,
            EffectiveDate           = System.today(),
            Type                    = 'FixedValue',
            ExpirationType          = 'Period',
            ExpirationPeriod        = 12,
            ExpirationPeriodUnit    = 'Months',
            FaceValue               = 1
        );
        insert vipaDef;
        insert new Voucher(
            VoucherDefinitionId    = vipaDef.Id,
            LoyaltyProgramMemberId = member.Id,
            EffectiveDate           = System.today(),
            ExpirationDate          = System.today().addYears(1),
            Status                  = VoucherConstants.STATUS_ISSUED,
            VoucherCode             = VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA + 'TEST0001'
        );

        Test.startTest();
        Integer issuedCount = VisaCardholderBatch.queryIssuedCountStatic(VisaBatchUploadConstants.TYPE_VISA_VIP_A);
        Test.stopTest();

        Assert.areEqual(1, issuedCount,
            'CodePrefix-based lookup must find the voucher even though Name does not match either VISA constant');
    }

    // Regression for the second 2026-08-20 fix: passing the legacy long-form type
    // (what every historical line item actually carries) must resolve to VIPA's
    // definition, not silently fall through to VIPB's.
    @isTest
    static void testQueryIssuedCountStatic_RecognizesLegacyLongFormType() {
        Account pa = insertPersonAccount('LegacyType', 'Counter', 'legacy.type.counter.visa@test.com');
        LoyaltyProgramMember member = insertMember(pa, 'WB-LEGACY-001');

        VoucherDefinition vipaDef = new VoucherDefinition(
            Name                    = 'VISA Infinite Privilege & Private Complimentary Night',
            CodePrefix              = VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA,
            CodeSuffix              = '',
            AutogeneratedCodeLength = 9,
            EffectiveDate           = System.today(),
            Type                    = 'FixedValue',
            ExpirationType          = 'Period',
            ExpirationPeriod        = 12,
            ExpirationPeriodUnit    = 'Months',
            FaceValue               = 1
        );
        insert vipaDef;
        insert new Voucher(
            VoucherDefinitionId    = vipaDef.Id,
            LoyaltyProgramMemberId = member.Id,
            EffectiveDate           = System.today(),
            ExpirationDate          = System.today().addYears(1),
            Status                  = VoucherConstants.STATUS_ISSUED,
            VoucherCode             = VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA + 'TEST0002'
        );

        Test.startTest();
        Integer issuedCount = VisaCardholderBatch.queryIssuedCountStatic(VisaBatchUploadConstants.LEGACY_TYPE_VISA_VIP_A);
        Test.stopTest();

        Assert.areEqual(1, issuedCount,
            'Legacy long-form "VISA VIP A" must resolve to VIPA\'s definition, not fall through to VIPB');
    }

    @isTest
    static void testBatch_ExistingMember_SetsStatusAndLinksAccountAndTags() {
        Account pa = insertPersonAccount('Existing', 'Member', 'existing.visa@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-001');
        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, 'existing.visa@test.com');

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'existing.visa@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'existing.visa@test.com', 'WB-MOCK-001', existingMember.Id) }
            }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [SELECT Status__c, Account__c, LoyaltyMember__c FROM VisaBatchUploadLineItem__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER, item.Status__c, 'Existing member should be flagged correctly');
        Assert.areEqual(pa.Id, item.Account__c, 'Account__c should point to the existing PersonAccount');
        Assert.areEqual(existingMember.Id, item.LoyaltyMember__c, 'LoyaltyMember__c should link the existing member');

        LoyaltyProgramMember member = [SELECT Tag__c, TagExpiryDate__c, RegisterSource__c, RegisterSourceType__c,
                                              LastRegisterSource__c, LastRegisterSourceType__c, LastRegisterDate__c
                                       FROM LoyaltyProgramMember WHERE Id = :existingMember.Id];
        Assert.isTrue(member.Tag__c != null && member.Tag__c.contains(VisaBatchUploadConstants.TAG_VIPA), 'Existing member should be tagged as a VIPA Visa cardholder');
        Assert.areEqual(Date.today().addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS), member.TagExpiryDate__c, 'Tag expiry should be 1 year from tagging');
        Assert.areNotEqual(VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER, member.RegisterSource__c, 'Existing member RegisterSource must NOT be overwritten');
        Assert.isNull(member.RegisterSourceType__c, 'Existing member RegisterSourceType must NOT be overwritten (audit field)');
        // Registration-history tracking (2026-07-15 per BG): the re-enrollment attempt
        // lands on the Last* fields only.
        Assert.areEqual(VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER, member.LastRegisterSource__c,
            'LastRegisterSource should record the Visa re-enrollment attempt');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA, member.LastRegisterSourceType__c,
            'LastRegisterSourceType should record the Visa channel type');
        Assert.areEqual(Date.today(), member.LastRegisterDate__c,
            'LastRegisterDate should record the attempt date');
    }

    // Regression for the 2026-07-22 duplicate-member bug
    // (docs/rca/visa-batch-duplicate-member-multi-account-rca.md): a guest with multiple
    // Person Accounts sharing an email/name — one plain guest Account, one holding the real
    // membership — must still be recognised as an existing member, not re-enrolled as a
    // duplicate. Runs against the REAL AccountSelectorImpl (no mock swap) so it actually
    // exercises the fixed selectPersonAccountsByEmails grouping, not just the Apex-side loop.
    @isTest
    static void testBatch_ExistingMemberWithMultipleAccountsSharingEmail_NotReEnrolled() {
        String email = 'multi.account@test.com';
        // Plain guest Account with no membership, sharing the same name/email.
        insertPersonAccount('Multi', 'Account', email);
        // The guest's real member Account.
        Account memberAccount = insertPersonAccount('Multi', 'Account', email);
        LoyaltyProgramMember existingMember = insertMember(memberAccount, 'WB-MOCK-MULTI-001');
        // insertMember only inserts the LoyaltyProgramMember; the real SOQL path this test
        // exercises (no AccountSelector mock) reads the membership back via
        // Account.withBanyanMembership__pc, which is the Person-Account shadow of
        // Contact.withBanyanMembership__c — wire that lookup so the real query sees it.
        // existingMember.ContactId is already resolved (insertMember re-queried
        // PersonContactId before inserting the member).
        update new Contact(Id = existingMember.ContactId, withBanyanMembership__c = existingMember.Id);

        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, email, 'Multi', 'Account');

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [SELECT Status__c, Account__c, LoyaltyMember__c FROM VisaBatchUploadLineItem__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER, item.Status__c,
            'The guest must be recognised as an existing member even with multiple Accounts sharing the email');
        Assert.areEqual(memberAccount.Id, item.Account__c, 'Account__c should point to the Account that actually holds the membership');
        Assert.areEqual(existingMember.Id, item.LoyaltyMember__c, 'LoyaltyMember__c must link the ORIGINAL member, not a new one');

        Integer memberCountForEmail = [
            SELECT COUNT() FROM LoyaltyProgramMember WHERE Contact.Account.PersonEmail = :email
        ];
        Assert.areEqual(1, memberCountForEmail, 'No duplicate LoyaltyProgramMember should be created for this guest');
    }

    // Regression for the same-day (2026-07-22, Weber-approved) revision: matching is
    // email-only, so a Visa file name that differs from the name already on the member
    // Account must NOT cause a duplicate member — and must not overwrite the existing name.
    // Runs against the REAL AccountSelectorImpl (no mock swap).
    @isTest
    static void testBatch_ExistingMember_NameMismatch_StillMatchedByEmail() {
        String email = 'name.mismatch@test.com';
        Account memberAccount = insertPersonAccount('Jasmine', 'Tan', email);
        LoyaltyProgramMember existingMember = insertMember(memberAccount, 'WB-MOCK-NAME-001');
        update new Contact(Id = existingMember.ContactId, withBanyanMembership__c = existingMember.Id);

        VisaBatchUpload__c upload = getUpload();
        // Visa file carries a different spelling/casing of the same guest's name.
        insert buildItem(upload.Id, email, 'Jasmin', 'Tann');

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [SELECT Status__c, Account__c, LoyaltyMember__c FROM VisaBatchUploadLineItem__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER, item.Status__c,
            'A name mismatch on the Visa file must not prevent matching an existing member by email');
        Assert.areEqual(existingMember.Id, item.LoyaltyMember__c, 'LoyaltyMember__c must link the ORIGINAL member, not a new one');

        Account reloaded = [SELECT FirstName, LastName FROM Account WHERE Id = :memberAccount.Id];
        Assert.areEqual('Jasmine', reloaded.FirstName, 'The existing member\'s name is authoritative and must not be overwritten by the Visa file');
        Assert.areEqual('Tan', reloaded.LastName, 'The existing member\'s name is authoritative and must not be overwritten by the Visa file');
    }

    @isTest
    static void testBatch_ExistingMember_CompStayEligible_StampsFlagOnExistingMember() {
        Account pa = insertPersonAccount('Eligible', 'Existing', 'eligible.existing@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-003');
        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c eligibleItem = buildItem(upload.Id, 'eligible.existing@test.com');
        eligibleItem.IsEligibleForCompStay__c = true;
        insert eligibleItem;

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'eligible.existing@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'eligible.existing@test.com', 'WB-MOCK-003', existingMember.Id) }
            }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        LoyaltyProgramMember member = [SELECT CompStayEligible__c FROM LoyaltyProgramMember WHERE Id = :existingMember.Id];
        Assert.isTrue(member.CompStayEligible__c, 'Comp-stay eligibility must be stamped on the EXISTING member so the flow issues the voucher without re-enrollment');

        // No VoucherDefinition data exists in the test context, so the audit stamp
        // records the eligible-but-not-found outcome rather than a voucher link.
        VisaBatchUploadLineItem__c item = [SELECT CompNightVoucherIssued__c, CompNightVoucherNote__c, Voucher__c FROM VisaBatchUploadLineItem__c LIMIT 1];
        Assert.isFalse(item.CompNightVoucherIssued__c, 'No voucher can be issued without voucher definitions in the test context');
        Assert.areEqual(VisaBatchUploadConstants.VOUCHER_NOTE_NOT_FOUND, item.CompNightVoucherNote__c, 'Note should record the eligible-but-not-found outcome');
        Assert.isNull(item.Voucher__c, 'No voucher record to link in the test context');
    }

    @isTest
    static void testBatch_ExistingMemberCount_IncrementedOnFinish() {
        Account pa = insertPersonAccount('Already', 'Enrolled', 'alreadyenrolled.visa@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-002');
        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, 'alreadyenrolled.visa@test.com');

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'alreadyenrolled.visa@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'alreadyenrolled.visa@test.com', 'WB-MOCK-002', existingMember.Id) }
            }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUpload__c result = [SELECT Status__c, ExistingMemberCount__c FROM VisaBatchUpload__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c, 'All-existing-member run should be Complete');
        Assert.areEqual(1, (Integer) result.ExistingMemberCount__c, 'ExistingMemberCount should be 1');
    }

    // Reprocess regression (2026-09-07): start() scopes a run to Pending/Failed rows only, so
    // finish() must recompute the parent summary from every line item rather than from the run's
    // own tallies. Before the fix, reprocessing VBU-0022's single failed row overwrote
    // 111/589/1 with 1/0/0 against 701 total rows, leaving the parent contradicting its children.
    // Here two rows are already in terminal state and out of scope; only the Failed row is
    // reprocessed, and the summary must still describe all three.
    @isTest
    static void testBatch_Reprocess_SummaryCountsWholeUploadNotJustReprocessedRows() {
        VisaBatchUpload__c upload = getUpload();

        VisaBatchUploadLineItem__c alreadyEnrolled = buildItem(upload.Id, 'done.enrolled@test.com');
        alreadyEnrolled.Status__c = VisaBatchUploadConstants.LINE_STATUS_ENROLLED;
        VisaBatchUploadLineItem__c alreadyExisting = buildItem(upload.Id, 'done.existing@test.com');
        alreadyExisting.Status__c = VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER;

        // The only row the reprocess actually has in scope.
        Account pa = insertPersonAccount('Retry', 'Member', 'retry.failed@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-023');
        VisaBatchUploadLineItem__c failedRow = buildItem(upload.Id, 'retry.failed@test.com');
        failedRow.Status__c = VisaBatchUploadConstants.LINE_STATUS_FAILED;

        insert new List<VisaBatchUploadLineItem__c>{ alreadyEnrolled, alreadyExisting, failedRow };

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'retry.failed@test.com' => new List<Account>{
                    buildMockMemberAccount(pa.Id, 'retry.failed@test.com', 'WB-MOCK-023', existingMember.Id)
                }
            }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUpload__c result = [
            SELECT Status__c, EnrolledCount__c, ExistingMemberCount__c, FailedCount__c
            FROM VisaBatchUpload__c WHERE Id = :upload.Id
        ];

        Assert.areEqual(1, (Integer) result.EnrolledCount__c,
            'The pre-existing Enrolled row must still be counted even though the reprocess never had it in scope');
        Assert.areEqual(2, (Integer) result.ExistingMemberCount__c,
            'The pre-existing Existing Member row plus the reprocessed row must both be counted');
        Assert.areEqual(0, (Integer) result.FailedCount__c, 'The reprocessed row is no longer failed');
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c,
            'With no failures left the upload must fall back to Complete');

        Integer summed = (Integer) result.EnrolledCount__c
                       + (Integer) result.ExistingMemberCount__c
                       + (Integer) result.FailedCount__c;
        Assert.areEqual(3, summed, 'The summary must account for every line item on the upload');
    }

    @isTest
    static void testStatusCount_NullSafeOnMissingStatus() {
        Assert.areEqual(0, VisaCardholderBatch.statusCount(null, VisaBatchUploadConstants.LINE_STATUS_FAILED),
            'A null count map must read as zero');
        Assert.areEqual(0, VisaCardholderBatch.statusCount(new Map<String, Integer>(), VisaBatchUploadConstants.LINE_STATUS_FAILED),
            'A status absent from the GROUP BY result must read as zero, not null');
        Assert.areEqual(7, VisaCardholderBatch.statusCount(
            new Map<String, Integer>{ VisaBatchUploadConstants.LINE_STATUS_FAILED => 7 },
            VisaBatchUploadConstants.LINE_STATUS_FAILED), 'A present status must read back its count');
    }

    @isTest
    static void testCountByStatusForUploadId_GroupsAllLineItems() {
        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c a = buildItem(upload.Id, 'grp.a@test.com');
        a.Status__c = VisaBatchUploadConstants.LINE_STATUS_ENROLLED;
        VisaBatchUploadLineItem__c b = buildItem(upload.Id, 'grp.b@test.com');
        b.Status__c = VisaBatchUploadConstants.LINE_STATUS_ENROLLED;
        VisaBatchUploadLineItem__c c = buildItem(upload.Id, 'grp.c@test.com');
        c.Status__c = VisaBatchUploadConstants.LINE_STATUS_FAILED;
        insert new List<VisaBatchUploadLineItem__c>{ a, b, c };

        Map<String, Integer> counts = VisaBatchUploadLineItemSelector.countByStatusForUploadId(upload.Id);

        Assert.areEqual(2, counts.get(VisaBatchUploadConstants.LINE_STATUS_ENROLLED), 'Two enrolled rows expected');
        Assert.areEqual(1, counts.get(VisaBatchUploadConstants.LINE_STATUS_FAILED), 'One failed row expected');
        Assert.isTrue(counts.isEmpty() == false, 'The grouped result must not be empty');
        Assert.isTrue(VisaBatchUploadLineItemSelector.countByStatusForUploadId(null).isEmpty(),
            'A null upload Id must return an empty map rather than querying');
    }

    @isTest
    static void testBatch_Finish_CompletesNormally_NoSuppressOption() {
        // Confirms the 2026-07-29 removal of suppressAlert (single-record consolidation
        // means there's no sibling batch left to defer the alert to): finish() now goes
        // straight into its alert block unconditionally — no suppressAlert guard to skip
        // it — and the batch must still complete cleanly. (Limits.getEmailInvocations()
        // can't be asserted here: Database.executeBatch's execute()/finish() run in their
        // own governor-limits context, invisible to the outer test method's Limits calls
        // even after Test.stopTest() — sendExistingMemberAlert's own unconditional-send
        // behavior is covered directly in VisaBatchUploadNotificationUtilsTest.)
        Account pa = insertPersonAccount('Always', 'Alert', 'alwaysalert.visa@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-ALWAYS');
        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, 'alwaysalert.visa@test.com');

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'alwaysalert.visa@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'alwaysalert.visa@test.com', 'WB-MOCK-ALWAYS', existingMember.Id) }
            }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUpload__c result = [SELECT Status__c, ExistingMemberCount__c FROM VisaBatchUpload__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c, 'Batch should still complete normally');
        Assert.areEqual(1, (Integer) result.ExistingMemberCount__c, 'ExistingMemberCount rollup must still be stamped');
    }

    @isTest
    static void testIsVipB_TypeBranching() {
        Assert.isFalse(VisaCardholderBatch.isVipB(VisaBatchUploadConstants.TYPE_VISA_VIP_A), 'VIPA type must not be treated as VIPB');
        Assert.isTrue(VisaCardholderBatch.isVipB(VisaBatchUploadConstants.TYPE_VISA_VIP_B), 'VIPB type must be treated as VIPB');
        Assert.isTrue(VisaCardholderBatch.isVipB(null), 'Blank/unrecognized type defaults to VIPB, mirroring the old upload-level fallback');
    }

    // Regression for the 2026-08-20 fix: every historical VisaBatchUploadLineItem__c
    // still carries the pre-2026-08-03 long-form CardholderType__c ('VISA VIP A'/
    // 'VISA VIP B') — found live in bg-partial with 4 still-Pending legacy-typed rows
    // that would have been mistagged/mistiered as VIPB if reprocessed. isVipB() must
    // recognize the legacy value as VIPA, not just the current short code.
    @isTest
    static void testIsVipB_RecognizesLegacyLongFormType() {
        Assert.isFalse(VisaCardholderBatch.isVipB(VisaBatchUploadConstants.LEGACY_TYPE_VISA_VIP_A), 'Legacy long-form VIPA value must not be treated as VIPB');
        Assert.isTrue(VisaCardholderBatch.isVipB(VisaBatchUploadConstants.LEGACY_TYPE_VISA_VIP_B), 'Legacy long-form VIPB value must be treated as VIPB');
    }

    @isTest
    static void testTagValueFor_MatchesCardholderType() {
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPA, VisaCardholderBatch.tagValueFor(VisaBatchUploadConstants.TYPE_VISA_VIP_A), 'VIPA type should map to the VIPA tag');
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPB, VisaCardholderBatch.tagValueFor(VisaBatchUploadConstants.TYPE_VISA_VIP_B), 'VIPB type should map to the VIPB tag');
    }

    // The key regression for single-record consolidation (2026-07-29): one upload whose
    // line items span BOTH cardholder types must tag/fast-track each row by its OWN
    // CardholderType__c, not a single flag read once from the upload (the old, fragile
    // upload-level isVipA/isVipB behavior the 2026-07-24 split was built to avoid).
    @isTest
    static void testBatch_MixedTypeUpload_BranchesPerItemNotPerUpload() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c vipaItem = buildItem(upload.Id, 'mixed.vipa@test.com');
        vipaItem.CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_A;
        VisaBatchUploadLineItem__c vipbItem = buildItem(upload.Id, 'mixed.vipb@test.com');
        vipbItem.CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B;
        insert new List<VisaBatchUploadLineItem__c>{ vipaItem, vipbItem };

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        Map<String, VisaBatchUploadLineItem__c> itemByEmail = new Map<String, VisaBatchUploadLineItem__c>();
        for (VisaBatchUploadLineItem__c item : [SELECT Email__c, Status__c, LoyaltyMember__c FROM VisaBatchUploadLineItem__c]) {
            itemByEmail.put(item.Email__c, item);
        }
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, itemByEmail.get('mixed.vipa@test.com').Status__c, 'VIPA row should enroll');
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, itemByEmail.get('mixed.vipb@test.com').Status__c, 'VIPB row should enroll');

        LoyaltyProgramMember vipaMember = [SELECT Tag__c, FastTrackEligible__c FROM LoyaltyProgramMember WHERE Id = :itemByEmail.get('mixed.vipa@test.com').LoyaltyMember__c];
        LoyaltyProgramMember vipbMember = [SELECT Tag__c, FastTrackEligible__c FROM LoyaltyProgramMember WHERE Id = :itemByEmail.get('mixed.vipb@test.com').LoyaltyMember__c];

        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPA, vipaMember.Tag__c, 'VIPA row in a mixed batch should tag VIPA, not the other row\'s type');
        Assert.isFalse(vipaMember.FastTrackEligible__c, 'VIPA row must not be fast-track stamped');
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPB, vipbMember.Tag__c, 'VIPB row in a mixed batch should tag VIPB, not the other row\'s type');
        Assert.isTrue(vipbMember.FastTrackEligible__c, 'VIPB row must be fast-track stamped even though the upload also has a VIPA row');

        VisaBatchUpload__c result = [SELECT Status__c, EnrolledCount__c FROM VisaBatchUpload__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c, 'Mixed-type upload should complete cleanly');
        Assert.areEqual(2, (Integer) result.EnrolledCount__c, 'Both rows should be counted as enrolled regardless of type');
    }

    @isTest
    static void testBatch_NewEnrollment_SetsEnrolledAndStampsLookups() {
        // Create the LoyaltyProgram before building the mock so the mock constructor
        // can query it — same pattern as EnrollmentUtilsTest.
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c newItem = buildItem(upload.Id, 'newvisa.cardholder@test.com');
        newItem.IsEligibleForCompStay__c = true;
        insert newItem;

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT Status__c, LoyaltyMember__c, Account__c
            FROM VisaBatchUploadLineItem__c LIMIT 1
        ];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, item.Status__c, 'New cardholder should be Enrolled');
        Assert.isNotNull(item.LoyaltyMember__c, 'LoyaltyMember__c should be stamped after enrollment');
        Assert.isNotNull(item.Account__c, 'Account__c should be stamped after enrollment');

        LoyaltyProgramMember member = [
            SELECT CompStayEligible__c, RegisterSource__c, RegisterSourceType__c, Enroll_Method__c,
                   LastRegisterSource__c, Tag__c, TagExpiryDate__c
            FROM LoyaltyProgramMember WHERE Id = :item.LoyaltyMember__c
        ];
        Assert.isTrue(member.CompStayEligible__c, 'CompStayEligible__c should be stamped from the line item flag');
        Assert.areEqual(VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER, member.RegisterSource__c, 'New enrollments register as Partner (BG 2026-07-10)');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA, member.RegisterSourceType__c,
            'New Visa enrollments derive RegisterSourceType = Visa (2026-07-15)');
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT, member.Enroll_Method__c,
            'Visa enrollments record the Email enroll-method default (only PMS - China honours the payload value)');
        Assert.isNull(member.LastRegisterSource__c, 'First-time enrollment must not stamp the registration-history fields');
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPA, member.Tag__c, 'VIPA uploads tag the member Visa Infinite Privilege & Private');
        Assert.areEqual(Date.today().addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS), member.TagExpiryDate__c, 'Tag expiry should be 1 year from tagging');

        // finish() comp-night voucher audit: eligible, but no VoucherDefinition data
        // exists in the test context → eligible-but-not-found outcome.
        VisaBatchUploadLineItem__c audited = [
            SELECT CompNightVoucherIssued__c, CompNightVoucherNote__c, Voucher__c
            FROM VisaBatchUploadLineItem__c WHERE Id = :item.Id
        ];
        Assert.isFalse(audited.CompNightVoucherIssued__c, 'No voucher can be issued without voucher definitions in the test context');
        Assert.areEqual(VisaBatchUploadConstants.VOUCHER_NOTE_NOT_FOUND, audited.CompNightVoucherNote__c, 'Note should record the eligible-but-not-found outcome');
    }

    // Regression for the 2026-07-13 CSV upload error: an account that exists but holds no
    // membership goes through EnrollmentUtils' CLONE path, which reads fields (Description,
    // UnifyRecordId__c) that the narrow selectPersonAccountsByEmails query does not include —
    // previously System.SObjectException failed the row. The batch now re-queries non-member
    // accounts with the full field set before enrolling.
    @isTest
    static void testBatch_ExistingNonMemberAccount_IsClonedAndEnrolled() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Account existingAccount = insertPersonAccount('Existing', 'NonMember', 'existing.nonmember@test.com');
        existingAccount.Description = 'Pre-existing guest notes.';
        update existingAccount;

        VisaBatchUpload__c upload = getUpload();
        // Same name as the Account: non-member reuse is name-matched since 2026-10-22.
        insert buildItem(upload.Id, 'existing.nonmember@test.com', 'Existing', 'NonMember');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT Status__c, Description__c, LoyaltyMember__c, Account__c
            FROM VisaBatchUploadLineItem__c LIMIT 1
        ];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, item.Status__c,
            'Existing non-member account should enroll via the clone path, not fail: ' + item.Description__c);
        Assert.isNotNull(item.LoyaltyMember__c, 'LoyaltyMember__c should be stamped after enrollment');
        Assert.isNotNull(item.Account__c, 'Account__c should be stamped after enrollment');
        Assert.areNotEqual(existingAccount.Id, item.Account__c,
            'The line item should link the CLONED account, not the original');

        Account clonedAccount = [SELECT Description FROM Account WHERE Id = :item.Account__c];
        Assert.isTrue(clonedAccount.Description.contains('Pre-existing guest notes.'),
            'The clone should carry over the original account Description');
    }

    // ─── Non-member Account reuse is name-matched (2026-10-22) ────────────────

    // Runs the batch over one upload and returns the single line item for the given email.
    static VisaBatchUploadLineItem__c runAndGetItem(Id uploadId, String email) {
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());
        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(uploadId), 200);
        Test.stopTest();
        return [SELECT Status__c, Description__c, LoyaltyMember__c, Account__c
                FROM VisaBatchUploadLineItem__c WHERE Email__c = :email LIMIT 1];
    }

    // A family member's or booker's Account sharing the email must not be cloned: the
    // cardholder gets a fresh Account built from the file and the other Account is untouched.
    @isTest
    static void testBatch_NonMemberAccountWithDifferentName_NotCloned_FreshAccountFromFile() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        String email = 'shared.family.visa@test.com';
        Account relative = insertPersonAccount('Haruetaya', 'Lohavibulsup', email);

        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, email, 'Luksanaporn', 'Lohavibulsup');

        VisaBatchUploadLineItem__c item = runAndGetItem(upload.Id, email);

        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, item.Status__c, 'Cardholder should still enroll: ' + item.Description__c);
        Assert.areNotEqual(relative.Id, item.Account__c, 'The member must not sit on the relative\'s Account');
        Account memberAccount = [SELECT FirstName, LastName, Description FROM Account WHERE Id = :item.Account__c];
        Assert.areEqual('Luksanaporn', memberAccount.FirstName, 'The fresh Account should carry the file\'s first name');
        Assert.areEqual('Lohavibulsup', memberAccount.LastName, 'The fresh Account should carry the file\'s last name');
        Assert.isFalse(memberAccount.Description.contains('Cloned from'), 'No existing Account should have been cloned');
        Account relativeAfter = [SELECT PersonEmail, Original_Email__c FROM Account WHERE Id = :relative.Id];
        Assert.areEqual(email, relativeAfter.PersonEmail, 'The relative\'s Account must keep its email');
        Assert.isNull(relativeAfter.Original_Email__c, 'The relative\'s email must not be moved off');
    }

    // The cardholder's own Account is cloned even when a newer relative's Account shares the email.
    @isTest
    static void testBatch_OwnAndRelativeAccountsShareEmail_ClonesOwnAccount() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        String email = 'own.and.relative.visa@test.com';
        Account own = insertPersonAccount('Luksanaporn', 'Lohavibulsup', email);
        Account relative = insertPersonAccount('Haruetaya', 'Lohavibulsup', email);

        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, email, 'Luksanaporn', 'Lohavibulsup');

        VisaBatchUploadLineItem__c item = runAndGetItem(upload.Id, email);

        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, item.Status__c, 'Cardholder should enroll: ' + item.Description__c);
        Account memberAccount = [SELECT FirstName, Description FROM Account WHERE Id = :item.Account__c];
        Assert.isTrue(memberAccount.Description.contains('Cloned from ' + own.Id), 'The member Account should be cloned from the cardholder\'s own Account');
        Assert.areEqual('Luksanaporn', memberAccount.FirstName, 'The member should carry the cardholder\'s name');
        Account relativeAfter = [SELECT PersonEmail, Original_Email__c FROM Account WHERE Id = :relative.Id];
        Assert.areEqual(email, relativeAfter.PersonEmail, 'The relative\'s Account must be untouched');
        Assert.isNull(relativeAfter.Original_Email__c, 'The relative\'s email must not be moved off');
    }

    // A case-only difference between the file and the Account still counts as the same name.
    @isTest
    static void testBatch_NonMemberAccount_CaseOnlyDifference_StillCloned() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        String email = 'case.only.visa@test.com';
        Account own = insertPersonAccount('Jose', 'Flores', email);

        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, email, ' JOSE', 'FLORES ');

        VisaBatchUploadLineItem__c item = runAndGetItem(upload.Id, email);

        Account memberAccount = [SELECT Description FROM Account WHERE Id = :item.Account__c];
        Assert.isTrue(memberAccount.Description.contains('Cloned from ' + own.Id), 'Case and surrounding spaces should not prevent the match');
    }

    // Accepted exact-match trade-off (Weber, 2026-10-21): a middle-name variant is NOT treated
    // as the same name, so the cardholder gets a fresh Account instead of the PMS profile.
    @isTest
    static void testBatch_NonMemberAccount_MiddleNameVariant_NotCloned() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        String email = 'middle.name.visa@test.com';
        Account pmsProfile = insertPersonAccount('Lianne Ai Ling', 'Lee', email);

        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, email, 'Lianne', 'Lee');

        VisaBatchUploadLineItem__c item = runAndGetItem(upload.Id, email);

        Assert.areNotEqual(pmsProfile.Id, item.Account__c, 'A middle-name variant must not reuse the Account');
        Account memberAccount = [SELECT FirstName, Description FROM Account WHERE Id = :item.Account__c];
        Assert.areEqual('Lianne', memberAccount.FirstName, 'The fresh Account should carry the file\'s name');
        Assert.isFalse(memberAccount.Description.contains('Cloned from'), 'Exact matching means no clone for a middle-name variant');
    }

    // Two pending lines for one email in a single run (possible via a same-day re-upload merged
    // into the upload plus a reprocess): only the LAST line is enrolled, and an Account chosen
    // for the earlier line must not be reused for it. execute() is called directly so the line
    // order is fixed; the start() query has no ORDER BY.
    @isTest
    static void testExecute_SameEmailLaterLineWithoutMatch_DoesNotReuseEarlierLinesAccount() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        String email = 'stale.choice.visa@test.com';
        Account firstHolderAccount = insertPersonAccount('First', 'Holder', email);

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c firstLine  = buildItem(upload.Id, email, 'First', 'Holder');
        VisaBatchUploadLineItem__c secondLine = buildItem(upload.Id, email, 'Second', 'Holder');
        insert new List<VisaBatchUploadLineItem__c>{ firstLine, secondLine };

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());
        List<VisaBatchUploadLineItem__c> scope = [
            SELECT Id, Email__c, FirstName__c, LastName__c, WithBanyanId__c, IsEligibleForCompStay__c,
                   CardholderType__c, Status__c, Description__c, Account__c, LoyaltyMember__c, VisaBatchUpload__c
            FROM VisaBatchUploadLineItem__c WHERE Id IN (:firstLine.Id, :secondLine.Id)
        ];
        List<VisaBatchUploadLineItem__c> ordered = scope[0].Id == firstLine.Id
            ? new List<VisaBatchUploadLineItem__c>{ scope[0], scope[1] }
            : new List<VisaBatchUploadLineItem__c>{ scope[1], scope[0] };

        Test.startTest();
        new VisaCardholderBatch(upload.Id).execute(null, ordered);
        Test.stopTest();

        VisaBatchUploadLineItem__c enrolled = [SELECT Status__c, Description__c, Account__c FROM VisaBatchUploadLineItem__c WHERE Id = :secondLine.Id];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, enrolled.Status__c, 'The later line should be enrolled: ' + enrolled.Description__c);
        Account memberAccount = [SELECT FirstName, Description FROM Account WHERE Id = :enrolled.Account__c];
        Assert.areEqual('Second', memberAccount.FirstName, 'The later line must get its own fresh Account');
        Assert.isFalse(memberAccount.Description.contains('Cloned from ' + firstHolderAccount.Id),
            'The Account chosen for the earlier line must not be cloned for the later line');
    }

    @isTest
    static void testBatch_NewEnrollment_NotCompStayEligible_LeavesFlagFalse() {
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c newItem = buildItem(upload.Id, 'noteligible.cardholder@test.com');
        newItem.IsEligibleForCompStay__c = false;
        insert newItem;

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT Status__c, LoyaltyMember__c, CompNightVoucherIssued__c, CompNightVoucherNote__c
            FROM VisaBatchUploadLineItem__c LIMIT 1
        ];
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_ENROLLED, item.Status__c, 'Non-eligible cardholder should still be Enrolled — eligibility only gates the voucher');
        Assert.isFalse(item.CompNightVoucherIssued__c, 'Voucher audit should show not issued for a non-eligible row');
        Assert.areEqual(VisaBatchUploadConstants.VOUCHER_NOTE_NOT_ELIGIBLE, item.CompNightVoucherNote__c, 'Note should record the not-eligible outcome');

        LoyaltyProgramMember member = [
            SELECT CompStayEligible__c FROM LoyaltyProgramMember WHERE Id = :item.LoyaltyMember__c
        ];
        Assert.isFalse(member.CompStayEligible__c, 'CompStayEligible__c should stay false when the file flag is false');
    }

    // Inactive/cancelled/suspended existing members are skipped entirely (per BG
    // 2026-07-14): Inactive Member line status, no tag / comp-stay stamping, and the
    // voucher audit records the skip. Not Failed — the upload completes cleanly and
    // Reprocess never retries them.
    @isTest
    static void testBatch_InactiveExistingMembers_SkippedCompletely() {
        Map<String, List<Account>> mockAccounts = new Map<String, List<Account>>();
        Map<String, Id> memberIdByEmail   = new Map<String, Id>();
        Map<String, String> statusByEmail = new Map<String, String>{
            'inactive.member@test.com'  => 'Inactive',
            'cancelled.member@test.com' => 'Cancelled',
            'suspended.member@test.com' => 'Suspended'
        };

        VisaBatchUpload__c upload = getUpload();
        Integer suffix = 0;
        for (String email : statusByEmail.keySet()) {
            suffix++;
            Account pa = insertPersonAccount('Skip', 'Member' + suffix, email);
            LoyaltyProgramMember member = insertMember(pa, 'WB-MOCK-INACT-' + suffix, statusByEmail.get(email));
            mockAccounts.put(email, new List<Account>{ buildMockMemberAccount(pa.Id, email, 'WB-MOCK-INACT-' + suffix, member.Id, statusByEmail.get(email)) });
            memberIdByEmail.put(email, member.Id);
            VisaBatchUploadLineItem__c item = buildItem(upload.Id, email);
            item.IsEligibleForCompStay__c = true;
            insert item;
        }

        AccountSelector.setInstance(new MockAccountSelector(mockAccounts));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        for (VisaBatchUploadLineItem__c item : [
                SELECT Email__c, Status__c, Description__c, Account__c, LoyaltyMember__c,
                       CompNightVoucherIssued__c, CompNightVoucherNote__c, Voucher__c
                FROM VisaBatchUploadLineItem__c]) {
            Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER, item.Status__c,
                statusByEmail.get(item.Email__c) + ' member should be marked Inactive Member, not processed');
            Assert.isNotNull(item.Account__c, 'Skipped rows still link the account for BG review');
            Assert.areEqual(memberIdByEmail.get(item.Email__c), item.LoyaltyMember__c, 'Skipped rows still link the member for BG review');
            Assert.isTrue(item.Description__c.contains(statusByEmail.get(item.Email__c)),
                'Description should name the member status that caused the skip');
            Assert.isFalse(item.CompNightVoucherIssued__c, 'No voucher may be issued to an inactive member');
            Assert.areEqual(VisaBatchUploadConstants.VOUCHER_NOTE_MEMBER_INACTIVE, item.CompNightVoucherNote__c,
                'Voucher audit should record the inactive-member skip');
            Assert.isNull(item.Voucher__c, 'No voucher record may be linked on a skipped row');
        }

        for (LoyaltyProgramMember member : [
                SELECT Tag__c, TagExpiryDate__c, CompStayEligible__c, FastTrackEligible__c
                FROM LoyaltyProgramMember WHERE Id IN :memberIdByEmail.values()]) {
            Assert.isNull(member.Tag__c, 'Inactive members must NOT be tagged');
            Assert.isNull(member.TagExpiryDate__c, 'Inactive members must NOT get a tag expiry');
            Assert.isFalse(member.CompStayEligible__c, 'Inactive members must NOT be comp-stay stamped');
            Assert.isFalse(member.FastTrackEligible__c, 'Inactive members must NOT be fast-track stamped');
        }

        VisaBatchUpload__c result = [SELECT Status__c, ExistingMemberCount__c, FailedCount__c FROM VisaBatchUpload__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c,
            'Skipped inactive members are not failures — the upload completes cleanly');
        Assert.areEqual(3, (Integer) result.ExistingMemberCount__c, 'Inactive members count as existing members on the rollup');
        Assert.areEqual(0, (Integer) result.FailedCount__c, 'Skips must not inflate FailedCount');
    }

    // Existing (active) VIPB members at Tier 1 get the fast-track flag (per BG
    // 2026-07-14) — the fast track only eases the Tier 1 → Tier 2 step.
    @isTest
    static void testBatch_ExistingVipbTier1Member_FastTrackStamped() {
        Account pa = insertPersonAccount('Vipb', 'TierOne', 'vipb.tier1@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-VIPB1');
        VisaBatchUpload__c upload = getUpload();
        upload.VoucherType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B;
        update upload;
        VisaBatchUploadLineItem__c item = buildItem(upload.Id, 'vipb.tier1@test.com');
        item.CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B;
        insert item;

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'vipb.tier1@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'vipb.tier1@test.com', 'WB-MOCK-VIPB1', existingMember.Id) }
            }
        ));
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock(
            new List<LoyaltyMemberTier>{ buildMockMemberTier(existingMember.Id, 1) }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        LoyaltyProgramMember member = [
            SELECT Tag__c, FastTrackEligible__c, FastTrackExpiryDate__c
            FROM LoyaltyProgramMember WHERE Id = :existingMember.Id
        ];
        Assert.isTrue(member.Tag__c.contains(VisaBatchUploadConstants.TAG_VIPB), 'Existing member should carry the VIPB tag');
        Assert.isTrue(member.FastTrackEligible__c, 'Existing VIPB member at Tier 1 should be fast-track stamped');
        Assert.areEqual(VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE, member.FastTrackExpiryDate__c,
            'Fast-track expiry should be the 31 Aug 2027 programme floor (BG spec 2026-07-14) — existing members get no activation-time extension');
    }

    // Existing VIPB members at Tier 2 or above gain nothing from the fast track and
    // must NOT be stamped — but they still get the tag and comp-stay treatment.
    @isTest
    static void testBatch_ExistingVipbTier2Member_NoFastTrack() {
        Account pa = insertPersonAccount('Vipb', 'TierTwo', 'vipb.tier2@test.com');
        LoyaltyProgramMember existingMember = insertMember(pa, 'WB-MOCK-VIPB2');
        VisaBatchUpload__c upload = getUpload();
        upload.VoucherType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B;
        update upload;
        VisaBatchUploadLineItem__c item = buildItem(upload.Id, 'vipb.tier2@test.com');
        item.CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B;
        insert item;

        AccountSelector.setInstance(new MockAccountSelector(
            new Map<String, List<Account>>{
                'vipb.tier2@test.com' => new List<Account>{ buildMockMemberAccount(pa.Id, 'vipb.tier2@test.com', 'WB-MOCK-VIPB2', existingMember.Id) }
            }
        ));
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock(
            new List<LoyaltyMemberTier>{ buildMockMemberTier(existingMember.Id, 2) }
        ));

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        LoyaltyProgramMember member = [
            SELECT Tag__c, FastTrackEligible__c, FastTrackExpiryDate__c
            FROM LoyaltyProgramMember WHERE Id = :existingMember.Id
        ];
        Assert.isTrue(member.Tag__c.contains(VisaBatchUploadConstants.TAG_VIPB), 'Existing member should still carry the VIPB tag');
        Assert.isFalse(member.FastTrackEligible__c, 'Existing VIPB member at Tier 2 must NOT be fast-track stamped');
        Assert.isNull(member.FastTrackExpiryDate__c, 'No fast-track expiry for a Tier 2 member');
    }

    // The import-time VIPB Tier-2 evaluation reuses LoyaltyMembershipService.TierCalculation;
    // its execute() is guarded with !Test.isRunningTest() (same convention as
    // AccountTriggerHandler — it needs real reservation/tier data), so the candidate
    // scope-building is covered here directly.
    @isTest
    static void testBuildTierEvalScopes_WrapsAccountsAsRealTimeScopes() {
        Account pa = insertPersonAccount('Scope', 'Builder', 'scope.builder@test.com');

        MockAccountSelector mock = new MockAccountSelector();
        mock.accountsByIds = new List<Account>{ pa };
        AccountSelector.setInstance(mock);

        List<LoyaltyMembershipService.AccountTierChange> scopes =
            VisaCardholderBatch.buildTierEvalScopes(new Set<Id>{ pa.Id });

        Assert.areEqual(1, scopes.size(), 'One scope per account');
        Assert.areEqual(pa.Id, scopes[0].record.Id, 'Scope should wrap the queried account');
        Assert.isFalse(scopes[0].isNewYearEvaluation, 'Import-time evaluation is a real-time calculation, not a new-year evaluation');
        Assert.isFalse(scopes[0].isActivateRongxingCard, 'Import-time evaluation is not a Rongxing activation');

        Assert.areEqual(0, VisaCardholderBatch.buildTierEvalScopes(new Set<Id>()).size(),
            'Empty account set must build no scopes (and issue no query)');
    }

    @isTest
    static void testBatch_Finish_Complete_WhenNoItems() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUpload__c result = [
            SELECT Status__c, EnrolledCount__c, FailedCount__c, ExistingMemberCount__c
            FROM VisaBatchUpload__c LIMIT 1
        ];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE, result.Status__c, 'No items should result in Complete');
        Assert.areEqual(0, (Integer) result.EnrolledCount__c,       'EnrolledCount should be 0');
        Assert.areEqual(0, (Integer) result.FailedCount__c,         'FailedCount should be 0');
        Assert.areEqual(0, (Integer) result.ExistingMemberCount__c, 'ExistingMemberCount should be 0');
    }

    @isTest
    static void testBatch_Finish_CompleteWithErrors_WhenEnrollmentFails() {
        // No LoyaltyProgram and no LoyaltyMembershipSelector mock — enrollment will throw
        // a NullPointerException when selectLoyaltyProgram returns null, which the batch
        // catch block converts into LINE_STATUS_FAILED and finish() → STATUS_COMPLETE_WITH_ERRORS.
        VisaBatchUpload__c upload = getUpload();
        insert buildItem(upload.Id, 'failenroll.visa@test.com');

        Test.startTest();
        Database.executeBatch(new VisaCardholderBatch(upload.Id), 200);
        Test.stopTest();

        VisaBatchUpload__c result = [SELECT Status__c, FailedCount__c FROM VisaBatchUpload__c LIMIT 1];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_COMPLETE_WITH_ERRORS, result.Status__c, 'Enrollment failure should result in Complete with Errors');
        Assert.areEqual(1, (Integer) result.FailedCount__c, 'FailedCount should be 1');
    }

    // ─── Mock: AccountSelector ────────────────────────────────────────────────
    // 2026-08-12: DigitalAlchemy — selectAccountByContactId added to AccountSelector.
    // IAccountSelector (bugfix-014, Member Portal portal-owned-Account guard); stubbed
    // here purely to satisfy the interface, not used by any VisaCardholderBatch test.

    private class MockAccountSelector implements AccountSelector.IAccountSelector {
        private Map<String, List<Account>> mockAccounts;
        // Accounts returned by selectAccountByIds — used by the buildTierEvalScopes test.
        private List<Account> accountsByIds = new List<Account>();

        MockAccountSelector() { this.mockAccounts = new Map<String, List<Account>>(); }
        MockAccountSelector(Map<String, List<Account>> accounts) { this.mockAccounts = accounts; }

        public Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> e)                                       { return mockAccounts; }
        public Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> e, Boolean useFullFieldSet)              { return mockAccounts; }
        public List<Account>            searchCustomer(String s)                                                            { return new List<Account>(); }
        public Account                  selectAccountById(Id i)                                                             { return null; }
        public Account                  selectAccountByContactId(Id contactId)                                              { return null; }
        public List<Account>            selectPersonAccountByFullNameAndEmail(String f, String l, String e, Boolean m)      { return new List<Account>(); }
        public List<Account>            selectNonMemberAccount(Set<Id> ids)                                                 { return new List<Account>(); }
        public List<Account>            selectMemberAccount(Set<Id> ids)                                                    { return new List<Account>(); }
        public List<Account>            selectMemberByFullNameAndPhone(String f, String l, Set<String> p)                   { return new List<Account>(); }
        public List<Account>            selectAccountByIds(Set<Id> ids)                                                     { return accountsByIds; }
        public List<Contact>            selectMemberByName(String f, String l)                                              { return new List<Contact>(); }
        public List<Contact>            selectMemberByEmail(String e)                                                       { return new List<Contact>(); }
        public List<Contact>            selectMemberByPhone(String p)                                                       { return new List<Contact>(); }
        public List<GuestPMSId__c>      selectGuestPMSIds(Id i)                                                            { return new List<GuestPMSId__c>(); }
        public List<GuestPMSId__c>      selectGuestPMSIds(Set<String> s)                                                   { return new List<GuestPMSId__c>(); }
        public List<GuestPMSId__c>      selectNonMemberGuestPMSIds(Set<String> s)                                          { return new List<GuestPMSId__c>(); }
        public List<GuestPMSId__c>      selectGuestPMSIds(Set<String> s, String e, String f, String l)                     { return new List<GuestPMSId__c>(); }
        public List<GuestPMSId__c>      selectGuestPMSIdsByPhone(Set<String> s, String p, String f, String l)              { return new List<GuestPMSId__c>(); }
        public List<ContactPointEmail>  selectContactPointEmail(Set<String> s)                                             { return new List<ContactPointEmail>(); }
        public List<ContactPointEmail>  selectContactPointEmailWithFirstName(Set<String> s, String f)                      { return new List<ContactPointEmail>(); }
        public List<ContactPointPhone>  selectContactPointPhone(Set<String> s)                                             { return new List<ContactPointPhone>(); }
        public List<ContactPointPhone>  selectContactPointPhoneWithLastName(Set<String> s, String l)                       { return new List<ContactPointPhone>(); }
        public List<ContactPointPhone>  selectContactPointPhoneWithFullName(Set<String> s, String f, String l)             { return new List<ContactPointPhone>(); }
        public List<Account>            selectMemberByMembershipNumber(String m)                                           { return new List<Account>(); }
        public void                     lockAccountForUpdate(Id accountId)                                                 {}
    }

    // ─── Mock: LoyaltyMembershipSelector ─────────────────────────────────────

    private class LoyaltyMembershipSelectorMock implements LoyaltyMembershipSelector.ILoyaltyMembershipSelector {
        private LoyaltyProgram programToReturn;
        // Injectable member-tier rows for the VIPB Tier-1 fast-track tests — the batch
        // resolves existing members' current tier via selectLoyaltyMemberTiers.
        private List<LoyaltyMemberTier> tiersToReturn = new List<LoyaltyMemberTier>();

        LoyaltyMembershipSelectorMock() {
            List<LoyaltyProgram> programs = [SELECT Id, Name FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
            this.programToReturn = programs.isEmpty() ? new LoyaltyProgram() : programs[0];
        }

        LoyaltyMembershipSelectorMock(List<LoyaltyMemberTier> tiers) {
            this();
            this.tiersToReturn = tiers;
        }

        public LoyaltyProgram selectLoyaltyProgram(String programName)                                                                   { return programToReturn; }
        public Integer getLatestMembershipNumber()                                                                                        { return 1; }
        public LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId)                                                 { return null; }
        public LoyaltyProgramMember selectLoyaltyProgramMember(Id contactId)                                                             { return null; }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByIds(Set<Id> memberIds)                                             { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds)                                     { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds)                                     { return new List<LoyaltyProgramMember>(); }
        public LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId)                                                    { return null; }
        public LoyaltyMemberTier selectLoyaltyMemberTier(Id loyaltyMemberId)                                                             { return null; }
        public List<LoyaltyProgramMember> selectReservationMember(String firstName, String lastName, String email)                       { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByName(String firstName, String lastName)                                          { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByEmail(String email)                                                              { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByPhone(String phone)                                                              { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByMemberId(String memberId)                                                        { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate)                          { return new List<LoyaltyProgramMember>(); }
        public List<AggregateResult> countNumberOfEnrolByProperty(String propertyId, Date sinceDate)                                     { return new List<AggregateResult>(); }
        public List<AggregateResult> getEnrollmentByPropertyMTD(Integer limitNumber)                                                     { return new List<AggregateResult>(); }
        public List<Voucher> selectVoucherByAccountId(Id accountId)                                                                      { return new List<Voucher>(); }
        public List<Voucher> selectAvailableVoucherByAccountId(Id accountId)                                                             { return new List<Voucher>(); }
        public List<Voucher> searchVoucherByVoucherNumber(String voucherNumber)                                                          { return new List<Voucher>(); }
        public List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames)                                         { return new List<VoucherDefinition>(); }
        public List<LoyaltyTier> selectLoyaltyTierWithBANYAN()                                                                           { return new List<LoyaltyTier>(); }
        public List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds)                                                                 { return new List<LoyaltyTier>(); }
        public List<MemberBenefit> selectMemberBenefit(Id accountId)                                                                     { return new List<MemberBenefit>(); }
        public List<LoyaltyTierBenefit> selectAllTierBenefit()                                                                           { return new List<LoyaltyTierBenefit>(); }
        public List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds)                                                       { return new List<LoyaltyTierBenefit>(); }
        public List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds)                                                        { return new List<BenefitFacility__c>(); }
        public Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds)                             { return new Map<Id, LoyaltyMemberTier>(); }
        public List<LoyaltyMemberTier> selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds)                                         { return tiersToReturn; }
        public List<JournalType> selectJournalType(Set<String> journalTypes)                                                             { return new List<JournalType>(); }
        public List<JournalSubType> selectJournalSubType(Set<String> journalSubTypes)                                                    { return new List<JournalSubType>(); }
        public Database.QueryLocator selectMembersWithExpiredVisaBenefits()                                                              { return Database.getQueryLocator([SELECT Id FROM LoyaltyProgramMember WHERE Id = null]); }
    }

    // ─── Mock: ReservationSelector ────────────────────────────────────────────

    // 2026-08-13: DigitalAlchemy — selectExistingReservationMasterDataIds added to
    // ReservationSelector.IReservationSelector (bugfix-016, dangling RoomType__c/RateType__c/
    // PaymentMethod__c guard); stubbed here purely to satisfy the interface.
    private class ReservationSelectorMock implements ReservationSelector.IReservationSelector {
        public List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId)                                                { return new List<Reservation__c>(); }
        public List<Reservation__c> selectReservationByAccountId(Id accountId)                                                          { return new List<Reservation__c>(); }
        public Reservation__c selectReservationByCombinedKey(String combinedKey)                                                         { return null; }
        public List<Reservation__c> selectReservationToday()                                                                            { return new List<Reservation__c>(); }
        public List<Reservation__c> selectMemberReservationToday()                                                                      { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountId(Id accountId)                                                   { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId, String excludeKey)                        { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds, Date startFromDate)                  { return new List<Reservation__c>(); }
        public Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds)                            { return new Map<Id, List<Reservation__c>>(); }
        public List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys)                                        { return new List<ReservationMasterData__c>(); }
        public List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate)                       { return new List<Reservation__c>(); }
        public List<EmailOTA__c> selectAllOTADomain()                                                                                   { return new List<EmailOTA__c>(); }
        public Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids)                                                              { return new Set<Id>(); }
    }

    // ─── WMP retry coverage (finish()) ──────────────────────────────────────
    // 2026-08-20: DigitalAlchemy
    // VoucherTriggerHandler.afterInsert now skips its WMP push while running inside
    // Batch Apex (System.isBatch()) to stop the queueable-limit collision documented in
    // docs/rca/visa-comp-night-voucher-queueable-limit-rca.md. finish() re-fires it for
    // anything this run left unsynced — see retryWMPNotificationForRun.

    private class MockHttpWMPSuccess implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody(req.getEndpoint().contains('token')
                ? '{"access_token":"mock_token","expires_in":7200}'
                : '{"code":0,"msg":"success"}');
            return res;
        }
    }

    private static void setNotifyToWMP(Boolean enabled) {
        TriggerActivation.VoucherTrigger voucherTrigger = new TriggerActivation.VoucherTrigger();
        voucherTrigger.isNotifyToWMP = enabled;
        TriggerActivation mock = new TriggerActivation();
        mock.isRunTrigger = true;
        mock.VOUCHER_TRIGGER = voucherTrigger;
        TriggerActivation.setInstance(mock);
    }

    @isTest
    static void testFinish_RetriesWMPNotificationForVouchersSkippedDuringBatch() {
        // WMP push disabled for setup so inserting the pre-existing unsynced voucher
        // below doesn't itself attempt a callout — isolates the assertion to finish()'s
        // own retry logic.
        setNotifyToWMP(false);

        Account pa = insertPersonAccount('ZZWMP', 'Retry', 'zzwmpretry@test.com');
        LoyaltyProgramMember member = insertMember(pa, 'ZZWMP0001');
        Account withContact = [SELECT PersonContactId FROM Account WHERE Id = :pa.Id];
        update new Contact(Id = withContact.PersonContactId, MobilePhone = '13800001111');

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c item = buildItem(upload.Id, 'zzwmpretry@test.com');
        item.Status__c              = VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER;
        item.LoyaltyMember__c       = member.Id;
        item.IsEligibleForCompStay__c = true;
        insert item;

        VoucherDefinition def = new VoucherDefinition(
            Name = 'ZZTEST WMP Retry Def', EffectiveDate = Date.today(), ExpirationDate = Date.today().addDays(30),
            ExpirationType = 'FixedDate', Type = 'FixedValue', FaceValue = 1
        );
        insert def;

        // Construct before inserting the voucher so runStartedAt precedes the voucher's
        // CreatedDate — retryWMPNotificationForRun only picks up vouchers from this run.
        VisaCardholderBatch batchInstance = new VisaCardholderBatch(upload.Id);

        Voucher voucher = new Voucher(
            Status = 'Issued', VoucherDefinitionId = def.Id, LoyaltyProgramMemberId = member.Id,
            VoucherCode = 'ZZWMPRETRY1', EffectiveDate = Date.today(), ExpirationDate = Date.today().addDays(30),
            Is_Synced_To_WMP__c = false
        );
        insert voucher;

        // Re-enable WMP push before finish() — mirrors the real sequence: execute()
        // skips it via System.isBatch(), finish() retries it.
        setNotifyToWMP(true);
        Test.setMock(HttpCalloutMock.class, new MockHttpWMPSuccess());

        Test.startTest();
        batchInstance.finish(null);
        Test.stopTest();

        Voucher updated = [SELECT Is_Synced_To_WMP__c FROM Voucher WHERE Id = :voucher.Id];
        Assert.isTrue(updated.Is_Synced_To_WMP__c, 'finish() should retry the WMP push for vouchers left unsynced during execute().');
    }

    @isTest
    static void testFinish_RetryWMPNotification_NoUnsyncedVouchers_DoesNothing() {
        setNotifyToWMP(true);
        Test.setMock(HttpCalloutMock.class, new MockHttpWMPSuccess());

        Account pa = insertPersonAccount('ZZWMP', 'AlreadySynced', 'zzwmpsynced@test.com');
        LoyaltyProgramMember member = insertMember(pa, 'ZZWMP0002');

        VisaBatchUpload__c upload = getUpload();
        VisaBatchUploadLineItem__c item = buildItem(upload.Id, 'zzwmpsynced@test.com');
        item.Status__c              = VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER;
        item.LoyaltyMember__c       = member.Id;
        item.IsEligibleForCompStay__c = true;
        insert item;

        VisaCardholderBatch batchInstance = new VisaCardholderBatch(upload.Id);

        Test.startTest();
        batchInstance.finish(null);
        Test.stopTest();

        // No unsynced vouchers exist for this member — finish() should complete cleanly
        // (the audit stamp itself is covered elsewhere; this just proves the new WMP
        // retry step doesn't error out when there's nothing to retry).
        VisaBatchUploadLineItem__c updatedItem = [SELECT CompNightVoucherNote__c FROM VisaBatchUploadLineItem__c WHERE Id = :item.Id];
        Assert.areEqual(VisaBatchUploadConstants.VOUCHER_NOTE_NOT_FOUND, updatedItem.CompNightVoucherNote__c, 'No voucher exists for this member, so the audit note should reflect that.');
    }
}
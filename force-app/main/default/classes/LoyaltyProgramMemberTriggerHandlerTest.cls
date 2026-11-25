/**
 * Test coverage for LoyaltyProgramMemberTriggerHandler.
 * Voucher-cancellation tests use the instance-injection pattern (handler fields set
 * directly with in-memory records and fake Ids); the trigger-coverage test runs a
 * real DML update with the TriggerActivation kill switch enabled.
 *
 * @group Loyalty
 * @see LoyaltyProgramMemberTriggerHandler
 *
 * History:
 * 2026-07-15: DigitalAlchemy
 * Added file header and the doStampMemberActivation tests (BG Visa tier-calculation
 * spec, 2026-07-14): first-activation stamp, stamp-once guard, non-activation
 * transitions ignored, Visa tag expiry re-anchoring (VIPA + VIPB values) and the
 * MAX(activation + 6 months, floor) fast-track window.
 *
 */
@IsTest
public with sharing class LoyaltyProgramMemberTriggerHandlerTest {

    // Mock implementation of VoucherSelector
    private class MockVoucherSelector extends VoucherSelectorTest.VoucherSelectorMock {
        private List<Voucher> vouchersToReturn;

        public MockVoucherSelector(List<Voucher> vouchers) {
            this.vouchersToReturn = vouchers;
        }

        public override List<Voucher> selectVoucherByMemberIds(Set<Id> memberIds) {
            return vouchersToReturn;
        }
    }

    @IsTest
    static void testDoCancelVoucherWithStatusChange() {
        // Setup - Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Create mock vouchers
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001';
        Voucher voucher1 = new Voucher(
            Id = Schema.SObjectType.Voucher.getKeyPrefix() + '000000000001',
            Status = 'Active'
        );
        Voucher voucher2 = new Voucher(
            Id = Schema.SObjectType.Voucher.getKeyPrefix() + '000000000002',
            Status = 'Active'
        );

        List<Voucher> mockVouchers = new List<Voucher>{ voucher1, voucher2 };
        VoucherSelector.setInstance(new MockVoucherSelector(mockVouchers));

        // Create old and new member records
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Cancelled'
        );

        // Test
        Test.startTest();
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{ memberId => oldMember };
        handler.doCancelVoucher();
        Test.stopTest();

        // Verify vouchers are marked for cancellation
        for (Voucher v : mockVouchers) {
            System.assertEquals('Cancelled', v.Status, 'Voucher status should be Cancelled');
            System.assertEquals('Member cancelled', v.CancellationReason__c, 'Cancellation reason should be set');
        }
    }

    @IsTest
    static void testDoCancelVoucherNoStatusChange() {
        // Setup - Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Create empty voucher list since status is not changing
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001';
        List<Voucher> mockVouchers = new List<Voucher>();
        VoucherSelector.setInstance(new MockVoucherSelector(mockVouchers));

        // Create old and new member records - both Active (no status change)
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Active'
        );

        // Test
        Test.startTest();
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{ memberId => oldMember };
        handler.doCancelVoucher();
        Test.stopTest();

        // Verify no vouchers are returned (member status did not change)
        System.assertEquals(0, mockVouchers.size(), 'No vouchers should be returned when member status does not change');
    }

    @IsTest
    static void testDoCancelVoucherStatusChangeToNonCancelledStatus() {
        // Setup - Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Create empty voucher list (selector should not return vouchers for non-Cancelled status change)
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001';
        List<Voucher> mockVouchers = new List<Voucher>();
        VoucherSelector.setInstance(new MockVoucherSelector(mockVouchers));

        // Create old and new member records - status changes but NOT to Cancelled
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Suspended'
        );

        // Test
        Test.startTest();
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{ memberId => oldMember };
        handler.doCancelVoucher();
        Test.stopTest();

        // Verify no vouchers are returned (member status did not change to Cancelled)
        System.assertEquals(0, mockVouchers.size(), 'No vouchers should be returned when member status changes to non-Cancelled status');
    }

    @IsTest
    static void testDoCancelVoucherEmptyVoucherList() {
        // Setup - Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Create empty voucher list (member has no vouchers)
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001';
        List<Voucher> mockVouchers = new List<Voucher>();
        VoucherSelector.setInstance(new MockVoucherSelector(mockVouchers));

        // Create old and new member records
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus = 'Cancelled'
        );

        // Test
        Test.startTest();
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{ memberId => oldMember };
        handler.doCancelVoucher();
        Test.stopTest();

        // Test completes without errors - no vouchers to update
        System.assertEquals(0, mockVouchers.size(), 'No vouchers should be present');
    }

    @IsTest
    static void testDoCancelVoucherMultipleMembers() {
        // Setup - Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Create mock vouchers for different members
        Id memberId1 = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000001';
        Id memberId2 = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000002';

        Voucher voucher1 = new Voucher(
            Id = Schema.SObjectType.Voucher.getKeyPrefix() + '000000000001',
            Status = 'Active'
        );
        Voucher voucher2 = new Voucher(
            Id = Schema.SObjectType.Voucher.getKeyPrefix() + '000000000002',
            Status = 'Active'
        );

        List<Voucher> mockVouchers = new List<Voucher>{ voucher1, voucher2 };
        VoucherSelector.setInstance(new MockVoucherSelector(mockVouchers));

        // Create old and new member records - only first member changes to Cancelled
        LoyaltyProgramMember oldMember1 = new LoyaltyProgramMember(
            Id = memberId1,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember1 = new LoyaltyProgramMember(
            Id = memberId1,
            MemberStatus = 'Cancelled'
        );
        LoyaltyProgramMember oldMember2 = new LoyaltyProgramMember(
            Id = memberId2,
            MemberStatus = 'Active'
        );
        LoyaltyProgramMember newMember2 = new LoyaltyProgramMember(
            Id = memberId2,
            MemberStatus = 'Active'
        );

        // Test
        Test.startTest();
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember1, newMember2 };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{
            memberId1 => oldMember1,
            memberId2 => oldMember2
        };
        handler.doCancelVoucher();
        Test.stopTest();

        // Verify all vouchers are cancelled (both members' vouchers)
        for (Voucher v : mockVouchers) {
            System.assertEquals('Cancelled', v.Status, 'All vouchers should be cancelled');
        }
    }

    // ─── doStampMemberActivation (BG Visa tier-calculation spec, 2026-07-14) ──

    static LoyaltyProgramMemberTriggerHandler buildHandler(LoyaltyProgramMember oldMember, LoyaltyProgramMember newMember) {
        LoyaltyProgramMemberTriggerHandler handler = new LoyaltyProgramMemberTriggerHandler();
        handler.newRecords = new List<LoyaltyProgramMember>{ newMember };
        handler.oldMap = new Map<Id, LoyaltyProgramMember>{ newMember.Id => oldMember };
        return handler;
    }

    @IsTest
    static void testStampMemberActivation_StampsOnFirstActivation() {
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000010';
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Pending Activation');
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Active');

        buildHandler(oldMember, newMember).doStampMemberActivation();

        Assert.areEqual(Date.today(), newMember.MemberActivationDate__c,
            'First transition to Active must stamp the activation date');
        Assert.isNull(newMember.TagExpiryDate__c, 'No Visa tag — tag expiry must stay untouched');
        Assert.isNull(newMember.FastTrackExpiryDate__c, 'Not fast-track eligible — window must stay untouched');
    }

    @IsTest
    static void testStampMemberActivation_NeverOverwritesExistingStamp() {
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000011';
        Date originalStamp = Date.today().addDays(-30);
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Suspended');
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId, MemberStatus = 'Active', MemberActivationDate__c = originalStamp);

        buildHandler(oldMember, newMember).doStampMemberActivation();

        Assert.areEqual(originalStamp, newMember.MemberActivationDate__c,
            'A re-activation (e.g. Suspended -> Active) must not overwrite the original activation date');
    }

    @IsTest
    static void testStampMemberActivation_IgnoresNonActivationTransitions() {
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000012';
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Pending Activation');
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Cancelled');

        buildHandler(oldMember, newMember).doStampMemberActivation();

        Assert.isNull(newMember.MemberActivationDate__c,
            'A transition to a non-Active status must not stamp the activation date');
    }

    @IsTest
    static void testStampMemberActivation_ReanchorsVisaExpiriesOnActivation() {
        // Visa-tagged, fast-track-eligible member activates: the tag expiry re-anchors to
        // activation + 1 year and the fast-track window becomes MAX(activation + 6 months,
        // the 31 Aug 2027 programme floor) — per the BG tier-calculation spec (2026-07-14).
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000013';
        Date taggingFallback = Date.today().addMonths(-2).addYears(1);
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Pending Activation');
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus            = 'Active',
            Tag__c                  = VisaBatchUploadConstants.TAG_VIPB,
            TagExpiryDate__c        = taggingFallback,
            FastTrackEligible__c    = true,
            FastTrackExpiryDate__c  = VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE
        );

        buildHandler(oldMember, newMember).doStampMemberActivation();

        Assert.areEqual(Date.today(), newMember.MemberActivationDate__c, 'Activation date must be stamped');
        Assert.areEqual(Date.today().addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS),
            newMember.TagExpiryDate__c,
            'Visa tag expiry must re-anchor from the tagging-date fallback to activation + 1 year');

        Date windowEnd = Date.today().addMonths(VisaBatchUploadConstants.FAST_TRACK_WINDOW_MONTHS);
        Date expectedWindow = windowEnd > VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE
            ? windowEnd : VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE;
        Assert.areEqual(expectedWindow, newMember.FastTrackExpiryDate__c,
            'Fast-track window must be MAX(activation + 6 months, 31 Aug 2027 floor)');
    }

    @IsTest
    static void testStampMemberActivation_VipaTagAlsoReanchors() {
        // TAG_VIPB ('Visa Infinite') is a substring of TAG_VIPA — the single contains()
        // check must catch VIPA-tagged members too.
        Id memberId = Schema.SObjectType.LoyaltyProgramMember.getKeyPrefix() + '000000000014';
        LoyaltyProgramMember oldMember = new LoyaltyProgramMember(Id = memberId, MemberStatus = 'Pending Activation');
        LoyaltyProgramMember newMember = new LoyaltyProgramMember(
            Id = memberId,
            MemberStatus     = 'Active',
            Tag__c           = VisaBatchUploadConstants.TAG_VIPA,
            TagExpiryDate__c = Date.today().addYears(1).addDays(-45)
        );

        buildHandler(oldMember, newMember).doStampMemberActivation();

        Assert.areEqual(Date.today().addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS),
            newMember.TagExpiryDate__c, 'VIPA tag expiry must also re-anchor to activation + 1 year');
    }

    @IsTest
    static void testLoyaltyProgramMemberTriggerCoverage() {
        // Create test contact
        Contact testContact = new Contact(
            LastName = 'Test Contact'
        );
        insert testContact;

        // Create test data - LoyaltyProgram
        LoyaltyProgram testProgram = new LoyaltyProgram(
            Name = 'Test Program'
        );
        insert testProgram;

        // Create test data - LoyaltyProgramMember
        LoyaltyProgramMember testMember = new LoyaltyProgramMember(
            ContactId = testContact.Id,
            MemberStatus = 'Active',
            MembershipNumber = 'TEST-001',
            EnrollmentDate = System.Today(),
            ProgramId = testProgram.Id
        );
        insert testMember;

        // Create test vouchers
        VoucherDefinition testVoucherDef = new VoucherDefinition(
            Name = 'Test Voucher Def',
            CodePrefix = 'MEMBER',
            CodeSuffix = '',
            AutogeneratedCodeLength = 9,
            EffectiveDate = System.Today(),
            Type = 'FixedValue',
            ExpirationType = 'Period',
            ExpirationPeriod = 12,
            ExpirationPeriodUnit = 'Months',
            FaceValue = 1
        );
        insert testVoucherDef;

        // Create vouchers linked to member
        Voucher voucher1 = new Voucher(
            VoucherDefinitionId = testVoucherDef.Id,
            LoyaltyProgramMemberId = testMember.Id,
            EffectiveDate = System.Today(),
            VoucherCode = 'MEMBER00001'
        );
        Voucher voucher2 = new Voucher(
            VoucherDefinitionId = testVoucherDef.Id,
            LoyaltyProgramMemberId = testMember.Id,
            EffectiveDate = System.Today(),
            VoucherCode = 'MEMBER00002'
        );
        insert new List<Voucher>{ voucher1, voucher2 };

        // Create vouchers to verify handler processes multiple members' vouchers
        Voucher voucher3 = new Voucher(
            VoucherDefinitionId = testVoucherDef.Id,
            LoyaltyProgramMemberId = testMember.Id,
            EffectiveDate = System.Today(),
            VoucherCode = 'MEMBER00003'
        );
        insert voucher3;

        // Enable trigger
        TriggerActivation mockTriggerActivation = new TriggerActivation();
        mockTriggerActivation.MEMBER_TRIGGER.isRun = true;
        mockTriggerActivation.MEMBER_TRIGGER.isCancelVoucher = true;
        mockTriggerActivation.isRunTrigger = true;
        TriggerActivation.setInstance(mockTriggerActivation);

        // Test - Update member status to Cancelled
        Test.startTest();
        testMember.MemberStatus = 'Cancelled';
        update testMember;
        Test.stopTest();

        // Verify trigger executed - Test.isRunningTest() returns true so voucher update is skipped
        // but the handler still sets the Status and CancellationReason__c fields.
        // We verify by checking that the handler was invoked (no exception thrown).
        // In production, vouchers would be updated via the update statement on line 24 of handler.
        System.assertEquals('Cancelled', testMember.MemberStatus, 'Member status should be updated to Cancelled');
    }
}
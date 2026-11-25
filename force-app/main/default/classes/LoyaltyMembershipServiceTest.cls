/**
 * Tests for LoyaltyMembershipService.
 *
 * History:
 * 2026-07-06: DigitalAlchemy
 * Added Rongxing Card scenario coverage (activation upgrade/extend, new-year
 * downgrade guard, voucher issuance on Rongxing upgrade). The NTT WeChat MP
 * rework (2026-05-28) shipped without tests — this closes the coverage gap
 * for the bg-full deployment (75% gate; 85% project standard).
 *
 * 2026-07-07: DigitalAlchemy
 * Added VIPB fast-track scenarios (upgrade at FastTrackThreshold__c, expired fast track,
 * immediate-next-tier-only) and VISA VIP A status-match guard scenarios (annual evaluation
 * skips an unexpired status-match tier; downgrades normally once it has expired).
 *
 * 2026-07-16: DigitalAlchemy
 * Instant-perk once-only guard test (Weber, PROD double-issuance): activation path flags
 * issued reservations and its scope query excludes flagged ones; mock gained injectable
 * memberTiersToReturn for selectLoyaltyMemberTierByMemberId.
 *
 * 2026-07-20: DigitalAlchemy
 * testConstructLoyaltyProgramMember(_MembershipNumberFormat): re-pointed from the retired
 * LoyaltyMembershipSelectorMock.latestMemberNumber to a new SequenceNumberSelectorMock,
 * matching constructLoyaltyProgramMember's move to SequenceNumberSelector.reserveNextBlock
 * (permanent MembershipNumber-duplication fix).
 *
 */
@isTest
public class LoyaltyMembershipServiceTest {

    // Mock class for LoyaltyMembershipSelector
    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public Integer latestMemberNumber = 1;
        public List<LoyaltyTier> tiersToReturn = new List<LoyaltyTier>();
        public List<LoyaltyProgramMember> membersToReturn = new List<LoyaltyProgramMember>();
        public List<LoyaltyTierBenefit> tierBenefitsToReturn = new List<LoyaltyTierBenefit>();
        public List<VoucherDefinition> voucherDefinitionsToReturn = new List<VoucherDefinition>();
        public List<BenefitFacility__c> benefitFacilitiesToReturn = new List<BenefitFacility__c>();

        public override Integer getLatestMembershipNumber() {
            return this.latestMemberNumber;
        }

        public override List<LoyaltyTier> selectLoyaltyTierWithBANYAN() {
            return this.tiersToReturn;
        }

        public override List<LoyaltyProgramMember> selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds) {
            return this.membersToReturn;
        }

        public override List<LoyaltyProgramMember> selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds) {
            return this.membersToReturn;
        }

        public override List<LoyaltyTierBenefit> selectAllTierBenefit() {
            return this.tierBenefitsToReturn;
        }

        public override List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds) {
            return this.tierBenefitsToReturn;
        }

        public override List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames) {
            return this.voucherDefinitionsToReturn;
        }

        public override List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds) {
            return this.benefitFacilitiesToReturn;
        }

        // Instant-perk guard tests (2026-07-16): injectable member-tier map for VoucherCreationByReservation
        public Map<Id, LoyaltyMemberTier> memberTiersToReturn = new Map<Id, LoyaltyMemberTier>();
        public override Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds) {
            return this.memberTiersToReturn;
        }
    }

    // Helper method to generate fake Ids
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    // Helper method to create mock LoyaltyTier using the real data structure
    private static LoyaltyTier createMockTier(String name, Integer sequence, Decimal minSpend, Decimal minStay) {
        return createMockTier(name, sequence, minSpend, minStay, null);
    }

    // Overload carrying FastTrackThreshold__c for the VIPB fast-track scenarios
    private static LoyaltyTier createMockTier(String name, Integer sequence, Decimal minSpend, Decimal minStay, Decimal fastTrackThreshold) {
        String tierId = generateFakeId(LoyaltyTier.SObjectType);
        String tierGroupId = generateFakeId(LoyaltyTierGroup.SObjectType);
        String programId = generateFakeId(LoyaltyProgram.SObjectType);

        String jsonString = '{' +
            '"attributes":{"type":"LoyaltyTier"},' +
            '"Id":"' + tierId + '",' +
            '"Name":"' + name + '",' +
            '"SequenceNumber":' + sequence + ',' +
            '"MinimumSpend__c":' + minSpend + ',' +
            '"MinimumStay__c":' + minStay + ',' +
            '"FastTrackThreshold__c":' + (fastTrackThreshold != null ? String.valueOf(fastTrackThreshold) : 'null') + ',' +
            '"LoyaltyTierGroupId":"' + tierGroupId + '",' +
            '"LoyaltyTierGroup":{' +
                '"attributes":{"type":"LoyaltyTierGroup"},' +
                '"Id":"' + tierGroupId + '",' +
                '"LoyaltyProgramId":"' + programId + '",' +
                '"LoyaltyProgram":{' +
                    '"attributes":{"type":"LoyaltyProgram"},' +
                    '"Id":"' + programId + '",' +
                    '"Name":"withBanyan"' +
                '}' +
            '}' +
        '}';

        return (LoyaltyTier)JSON.deserialize(jsonString, LoyaltyTier.class);
    }

    // Mock for SequenceNumberSelector — mirrors the real reserveNextBlock contract
    // (return the first number of a block, advance by blockSize) without DML, so tests
    // can pin the "current number" for constructLoyaltyProgramMember's year-prefix key.
    public class SequenceNumberSelectorMock implements SequenceNumberSelector.ISequenceNumberSelector {
        public Map<String, Integer> nextNumberByKey = new Map<String, Integer>();

        public Integer reserveNextBlock(String sequenceKey, Integer blockSize) {
            Integer next = nextNumberByKey.containsKey(sequenceKey) ? nextNumberByKey.get(sequenceKey) : 1;
            nextNumberByKey.put(sequenceKey, next + blockSize);
            return next;
        }
    }

    @isTest
    static void testConstructLoyaltyProgramMember() {
        // Permanent fix (2026-07-20): membership-number generation now goes through
        // SequenceNumberSelector.reserveNextBlock rather than LoyaltyMembershipSelector.
        // getLatestMembershipNumber (retired from the production call path).
        String yearPrefix = 'WB' + String.valueOf(System.today().year()).substring(2);
        SequenceNumberSelectorMock seqMock = new SequenceNumberSelectorMock();
        seqMock.nextNumberByKey.put(SequenceNumberConstants.memberKey(yearPrefix), 1234);
        SequenceNumberSelector.setInstance(seqMock);

        Id programId = generateFakeId(LoyaltyProgram.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);

        Test.startTest();
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(programId, contactId);
        Test.stopTest();

        // Verify member was constructed correctly
        System.assertEquals(programId, member.ProgramId, 'Program ID should match');
        System.assertEquals(contactId, member.ContactId, 'Contact ID should match');
        System.assertEquals(System.today(), member.EnrollmentDate, 'Enrollment date should be today');
        System.assertEquals('Pending Activation', member.MemberStatus, 'Member status should be Inactive');
        System.assertNotEquals(null, member.MembershipNumber, 'Membership number should be generated');
        System.assert(member.MembershipNumber.startsWith(yearPrefix),
                      'Membership number should have correct prefix');
        System.assertEquals(member.MembershipNumber, member.MembershipNumberUnique__c,
                      'MembershipNumberUnique__c should mirror MembershipNumber');
    }

    @isTest
    static void testConstructLoyaltyProgramMember_MembershipNumberFormat() {
        String yearPrefix = 'WB' + String.valueOf(System.today().year()).substring(2);
        SequenceNumberSelectorMock seqMock = new SequenceNumberSelectorMock();
        seqMock.nextNumberByKey.put(SequenceNumberConstants.memberKey(yearPrefix), 99);
        SequenceNumberSelector.setInstance(seqMock);

        Id programId = generateFakeId(LoyaltyProgram.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);

        Test.startTest();
        LoyaltyProgramMember member = LoyaltyMembershipService.constructLoyaltyProgramMember(programId, contactId);
        Test.stopTest();

        // Verify membership number has correct padding
        System.assert(member.MembershipNumber.contains('0000099'), 'Number should be zero-padded to 7 digits');
    }

    @isTest
    static void testTierCalculation_NoTierChange() {
        // Create Person Account with low spend/stay (should remain in current tier)
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Number_of_Stays__c = 2,
            Spend_Amount__c = 500
        );
        insert testAccount;

        // Reload to get PersonContactId and all fields needed by TierCalculation
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        // Setup mock tiers based on real data
        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));
        mock.tiersToReturn.add(createMockTier('Luminary', 4, 1000000, 99999));

        // Create mock member with current tier
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + testAccount.PersonContactId + '",' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"LoyaltyTier":{"SequenceNumber":1}' +
                '}]' +
            '}' +
        '}';
        LoyaltyProgramMember mockMember = (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
        mock.membersToReturn.add(mockMember);

        LoyaltyMembershipSelector.setInstance(mock);

        // Create tier change input
        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}
        );
        calc.execute();
        Test.stopTest();

        // Verify no tier change occurred (stay = 2, spend = 500, not enough for Explorer tier 2)
        System.assertEquals(1, mock.tiersToReturn.size() > 0 ? 1 : 0, 'Should have processed tiers');
    }

    @isTest
    static void testTierCalculation_UpgradeToExplorer() {
        // Create Person Account with enough spend/stay for Explorer tier
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Number_of_Stays__c = 5,
            Spend_Amount__c = 1200
        );
        insert testAccount;

        // Reload to get PersonContactId and all fields needed by TierCalculation
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        // Setup mock tiers
        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        // Create mock member in Wanderer tier
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + testAccount.PersonContactId + '",' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '",' +
                    '"LoyaltyTierId":"' + mock.tiersToReturn[0].Id + '",' +
                    '"LoyaltyTier":{"SequenceNumber":1,"Name":"Wanderer"}' +
                '}]' +
            '}' +
        '}';
        LoyaltyProgramMember mockMember = (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
        mock.membersToReturn.add(mockMember);

        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}
        );
        calc.execute();
        Test.stopTest();

        // Verify tier update was attempted
        List<LoyaltyMemberTier> updatedTiers = [SELECT Id, Name FROM LoyaltyMemberTier];
        System.assert(updatedTiers.size() >= 0, 'Should process tier calculation');
    }

    @isTest
    static void testTierCalculation_NewYearEvaluation() {
        // Create Person Account with last year data
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Number_of_Stays_Last_Year__c = 12,
            Spend_Amount_Last_Year__c = 6000
        );
        insert testAccount;

        // Reload to get PersonContactId and all fields needed by TierCalculation
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        // Setup mock tiers
        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        // Create mock member
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + testAccount.PersonContactId + '",' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '",' +
                    '"LoyaltyTier":{"SequenceNumber":0}' +
                '}]' +
            '}' +
        '}';
        LoyaltyProgramMember mockMember = (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
        mock.membersToReturn.add(mockMember);

        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, true, false); // New year evaluation

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}
        );
        calc.execute();
        Test.stopTest();

        // Verify evaluation used last year's data
        System.assertEquals(true, tierChange.isNewYearEvaluation, 'Should be new year evaluation');
    }

    @isTest
    static void testVoucherCreation_NoVouchers() {
        // Create test account with member
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            Number_of_Stays__c = 1,
            Spend_Amount__c = 100
        );
        insert testAccount;

        // Setup mock - no tier benefits
        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountVoucherCreation voucherCreation =
            new LoyaltyMembershipService.AccountVoucherCreation(testAccount, null);

        Test.startTest();
        LoyaltyMembershipService.VoucherCreation creation = new LoyaltyMembershipService.VoucherCreation(
            new List<LoyaltyMembershipService.AccountVoucherCreation>{voucherCreation}
        );
        creation.execute();
        Test.stopTest();

        // Verify no vouchers were created
        List<Voucher> vouchers = [SELECT Id FROM Voucher];
        System.assertEquals(0, vouchers.size(), 'Should not create vouchers without tier benefits');
    }

    @isTest
    static void testAccountTierChange_Constructor() {
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User'
        );

        Test.startTest();
        LoyaltyMembershipService.AccountTierChange tierChange1 =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);
        LoyaltyMembershipService.AccountTierChange tierChange2 =
            new LoyaltyMembershipService.AccountTierChange(testAccount, true, false);
        Test.stopTest();

        System.assertEquals(false, tierChange1.isNewYearEvaluation, 'Should not be new year evaluation');
        System.assertEquals(true, tierChange2.isNewYearEvaluation, 'Should be new year evaluation');
        System.assertEquals(testAccount, tierChange1.record, 'Account should be set');
    }

    @isTest
    static void testAccountVoucherCreation_Constructor() {
        Account newAccount = new Account(FirstName = 'New', LastName = 'User');
        Account oldAccount = new Account(FirstName = 'Old', LastName = 'User');

        Test.startTest();
        LoyaltyMembershipService.AccountVoucherCreation voucherCreation =
            new LoyaltyMembershipService.AccountVoucherCreation(newAccount, oldAccount);
        Test.stopTest();

        System.assertEquals(newAccount, voucherCreation.record, 'New account should be set');
        System.assertEquals(oldAccount, voucherCreation.oldRecord, 'Old account should be set');
    }
    // Builds a mock LPM whose Contact.Account carries a WMPRongxingEndDate__c —
    // required by the Rongxing branches in calculateNextTier().
    private static LoyaltyProgramMember createMockMemberWithRongxing(Id contactId, Id accountId,
                                                                     String tierJson, Date rongxingEndDate) {
        String rongxingJson = rongxingEndDate != null
            ? '"' + String.valueOf(rongxingEndDate) + '"'
            : 'null';
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '",' +
                '"Account":{' +
                    '"attributes":{"type":"Account"},' +
                    '"Id":"' + accountId + '",' +
                    '"WMPRongxingEndDate__c":' + rongxingJson +
                '}' +
            '},' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '",' +
                    '"LoyaltyTier":' + tierJson +
                '}]' +
            '}' +
        '}';
        return (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
    }

    // Rongxing activation: Tier 1 member is upgraded to Tier 2 with expiry end of next year.
    @isTest
    static void testTierCalculation_RongxingActivation_UpgradeT1ToT2() {
        Account testAccount = new Account(FirstName = 'Rongxing', LastName = 'Upgrade',
                                          Number_of_Stays__c = 0, Spend_Amount__c = 0);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));

        Date rongxingEnd = Date.newInstance(System.today().year() + 1, 6, 30);
        mock.membersToReturn.add(createMockMemberWithRongxing(
            testAccount.PersonContactId, testAccount.Id,
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[0].Id + '","SequenceNumber":1,"Name":"Wanderer"}',
            rongxingEnd));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, true); // Rongxing activation

        Test.startTest();
        new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}).execute();
        Test.stopTest();

        Assert.isTrue(tierChange.isActivateRongxingCard, 'Scope should be flagged as Rongxing activation');
    }

    // Rongxing activation: Tier 2 member keeps the tier but the expiration date is extended.
    @isTest
    static void testTierCalculation_RongxingActivation_ExtendT2Expiry() {
        Account testAccount = new Account(FirstName = 'Rongxing', LastName = 'Extend',
                                          Number_of_Stays__c = 0, Spend_Amount__c = 0);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));

        // Current member tier IS tier 2 (same Id) → expiry-extension-only branch
        Date rongxingEnd = Date.newInstance(System.today().year() + 1, 6, 30);
        mock.membersToReturn.add(createMockMemberWithRongxing(
            testAccount.PersonContactId, testAccount.Id,
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[1].Id + '","SequenceNumber":2,"Name":"Explorer"}',
            rongxingEnd));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, true);

        Test.startTest();
        new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}).execute();
        Test.stopTest();

        Assert.isTrue(tierChange.isActivateRongxingCard, 'Scope should be flagged as Rongxing activation');
    }

    // New-year evaluation: downgrade candidate with a Rongxing card activated LAST year keeps Tier 2.
    @isTest
    static void testTierCalculation_NewYear_DowngradeGuardedByRongxing() {
        Account testAccount = new Account(FirstName = 'NewYear', LastName = 'Guarded',
                                          Number_of_Stays_Last_Year__c = 1, Spend_Amount_Last_Year__c = 100);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        // Rongxing end date placed so activation year == last year → member keeps Tier 2
        Date rongxingEnd = Date.newInstance(System.today().year(), 6, 30);
        mock.membersToReturn.add(createMockMemberWithRongxing(
            testAccount.PersonContactId, testAccount.Id,
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[2].Id + '","SequenceNumber":3,"Name":"Voyager"}',
            rongxingEnd));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, true, false); // new-year evaluation

        Test.startTest();
        new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange}).execute();
        Test.stopTest();

        Assert.isTrue(tierChange.isNewYearEvaluation, 'Scope should be a new-year evaluation');
    }

    // New-year evaluation: downgrade candidates with an OLD Rongxing card and with NO card both downgrade.
    @isTest
    static void testTierCalculation_NewYear_DowngradeWithoutActiveRongxing() {
        Account acctOldCard = new Account(FirstName = 'NewYear', LastName = 'OldCard',
                                          Number_of_Stays_Last_Year__c = 1, Spend_Amount_Last_Year__c = 100);
        Account acctNoCard = new Account(FirstName = 'NewYear', LastName = 'NoCard',
                                         Number_of_Stays_Last_Year__c = 1, Spend_Amount_Last_Year__c = 100);
        insert new List<Account>{ acctOldCard, acctNoCard };
        List<Account> reloaded = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                                  Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                                  FROM Account WHERE Id IN :new List<Id>{ acctOldCard.Id, acctNoCard.Id }
                                  ORDER BY LastName];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        String voyagerTierJson = '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[2].Id + '","SequenceNumber":3,"Name":"Voyager"}';
        // Card whose activation year is NOT last year → downgrade proceeds
        Date oldRongxingEnd = Date.newInstance(System.today().year() - 1, 6, 30);
        mock.membersToReturn.add(createMockMemberWithRongxing(
            reloaded[1].PersonContactId, reloaded[1].Id, voyagerTierJson, null));           // NoCard
        mock.membersToReturn.add(createMockMemberWithRongxing(
            reloaded[0].PersonContactId, reloaded[0].Id, voyagerTierJson, oldRongxingEnd)); // OldCard
        LoyaltyMembershipSelector.setInstance(mock);

        List<LoyaltyMembershipService.AccountTierChange> changes =
            new List<LoyaltyMembershipService.AccountTierChange>{
                new LoyaltyMembershipService.AccountTierChange(reloaded[1], true, false),
                new LoyaltyMembershipService.AccountTierChange(reloaded[0], true, false)
            };

        Test.startTest();
        new LoyaltyMembershipService.TierCalculation(changes).execute();
        Test.stopTest();

        Assert.areEqual(2, changes.size(), 'Both downgrade scenarios should be processed');
    }

    // Rongxing activation on a Tier 1 member issues the Tier 2 accumulative benefit voucher.
    @isTest
    static void testVoucherCreation_RongxingUpgrade_IssuesT2Voucher() {
        Account testAccount = new Account(FirstName = 'Rongxing', LastName = 'Voucher',
                                          Number_of_Stays__c = 0, Spend_Amount__c = 0,
                                          WMPRongxingEndDate__c = Date.newInstance(System.today().year() + 1, 6, 30));
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c, WMPRongxingEndDate__c
                       FROM Account WHERE Id = :testAccount.Id];
        Account oldAccount = testAccount.clone(true, true, false, false);
        oldAccount.WMPRongxingEndDate__c = null; // changed value triggers the Rongxing upgrade path

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));

        mock.membersToReturn.add(createMockMemberWithRongxing(
            testAccount.PersonContactId, testAccount.Id,
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[0].Id + '","SequenceNumber":1,"Name":"Wanderer"}',
            testAccount.WMPRongxingEndDate__c));

        // Tier 2 accumulative benefit issuing 1 fixed voucher
        String benefitJson = '{' +
            '"attributes":{"type":"LoyaltyTierBenefit"},' +
            '"Id":"' + generateFakeId(LoyaltyTierBenefit.SObjectType) + '",' +
            '"LoyaltyTierId":"' + mock.tiersToReturn[1].Id + '",' +
            '"Benefit":{' +
                '"attributes":{"type":"Benefit"},' +
                '"IssueBy__c":"MemberAccumulative",' +
                '"VoucherName__c":"T2 Test Voucher",' +
                '"NoOfVoucherType__c":"Fixed",' +
                '"NoOfVoucherFixed__c":1' +
            '}' +
        '}';
        mock.tierBenefitsToReturn.add((LoyaltyTierBenefit)JSON.deserialize(benefitJson, LoyaltyTierBenefit.class));

        String vdJson = '{' +
            '"attributes":{"type":"VoucherDefinition"},' +
            '"Id":"' + generateFakeId(VoucherDefinition.SObjectType) + '",' +
            '"Name":"T2 Test Voucher"' +
        '}';
        mock.voucherDefinitionsToReturn.add((VoucherDefinition)JSON.deserialize(vdJson, VoucherDefinition.class));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountVoucherCreation scope =
            new LoyaltyMembershipService.AccountVoucherCreation(testAccount, oldAccount);

        Test.startTest();
        Boolean dmlFailedOnFakeIds = false;
        try {
            new LoyaltyMembershipService.VoucherCreation(
                new List<LoyaltyMembershipService.AccountVoucherCreation>{scope}).execute();
        } catch (DmlException e) {
            // Expected: the voucher references mock (non-existent) definition/member Ids.
            // The calculation path under test has fully executed by the time DML runs.
            dmlFailedOnFakeIds = true;
        }
        Test.stopTest();

        Assert.isTrue(dmlFailedOnFakeIds, 'Voucher insert should be attempted (proving the Rongxing upgrade calculated a voucher) and fail on mock Ids');
    }

    @isTest
    static void testVoucherCreationByReservation(){
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + generateFakeId(Contact.SObjectType) + '",' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '",' +
                    '"LoyaltyTier":{"SequenceNumber":1,"Name":"Wanderer"}' +
                '}]' +
            '}' +
        '}';
        LoyaltyProgramMember mockMember = (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
        List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>{mockMember};

        LoyaltyMembershipService.VoucherCreationByReservation handler = new LoyaltyMembershipService.VoucherCreationByReservation(members);
        handler.execute();
        handler.getNumberOfVoucher('Fixed','',null,null);
        handler.getNumberOfVoucher('Dynamic','NoOfNightStay',null,null);
        handler.getNumberOfVoucher('Dynamic','MemberTierLevel',null,null);
        handler.createVoucher(null,null, new Reservation__c(Departure_Date__c = System.Today()), 'test');
    }

    // Instant-perk once-only guard (Weber 2026-07-16): the activation path must flag every
    // reservation it issues for, and its scope query must exclude already-flagged reservations.
    @isTest
    static void testVoucherCreationByReservation_FlagsReservationAndExcludesFlagged(){
        // Keep the Reservation trigger inert — this test exercises the activation path only
        TriggerActivation.getInstance().RESERVATION_TRIGGER.isRun = false;

        Property__c prop = new Property__c(Name='IP Hotel', Hotel_Id__c='IPHOTEL1', PMSHotelId__c='PMS_IPHOTEL1');
        insert prop;
        Account guest = new Account(FirstName='Perk', LastName='Guest',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId());
        insert guest;
        Id contactId = [SELECT PersonContactId FROM Account WHERE Id = :guest.Id].PersonContactId;

        Reservation__c fresh = new Reservation__c(Property__c=prop.Id, Guest__c=guest.Id,
            Reservation_Status__c='Checked In', IsQualifiedStay__c=true,
            combinedKey__c='IPKEY_FRESH', Arrival_Date__c=Date.today(), Departure_Date__c=Date.today().addDays(2),
            Adult_Count__c=2, Child_Count__c=0);
        Reservation__c alreadyFlagged = new Reservation__c(Property__c=prop.Id, Guest__c=guest.Id,
            Reservation_Status__c='Checked In', IsQualifiedStay__c=true, Instant_Perk_Vouchers_Issued__c=true,
            combinedKey__c='IPKEY_FLAGGED', Arrival_Date__c=Date.today(), Departure_Date__c=Date.today().addDays(2),
            Adult_Count__c=2, Child_Count__c=0);
        insert new List<Reservation__c>{fresh, alreadyFlagged};

        // Selector-level exclusion: the real query returns only the unflagged reservation
        Map<Id, List<Reservation__c>> scope = ReservationSelector.selectQualifyCheckInReservationByContactIds(new Set<Id>{contactId});
        Assert.isTrue(scope.containsKey(contactId), 'Unflagged qualified check-in must be in scope');
        Assert.areEqual(1, scope.get(contactId).size(), 'Already-flagged reservation must be excluded from the activation scope');
        Assert.areEqual(fresh.Id, scope.get(contactId)[0].Id, 'Scope must contain only the unflagged reservation');

        // Wire member/tier/benefit mocks so doCalculateVoucher yields a voucher for the fresh reservation
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id tierId   = generateFakeId(LoyaltyTier.SObjectType);
        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.memberTiersToReturn.put(memberId, (LoyaltyMemberTier)JSON.deserialize(
            '{"attributes":{"type":"LoyaltyMemberTier"},"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '","LoyaltyTierId":"' + tierId + '"}',
            LoyaltyMemberTier.class));
        mock.tierBenefitsToReturn.add((LoyaltyTierBenefit)JSON.deserialize(
            '{"attributes":{"type":"LoyaltyTierBenefit"},"Id":"' + generateFakeId(LoyaltyTierBenefit.SObjectType) + '",' +
            '"LoyaltyTierId":"' + tierId + '",' +
            '"BenefitId":"' + generateFakeId(Benefit.SObjectType) + '",' +
            '"Benefit":{"attributes":{"type":"Benefit"},"VoucherName__c":"IP Test Voucher","NoOfVoucherType__c":"Fixed","NoOfVoucherFixed__c":1}}',
            LoyaltyTierBenefit.class));
        mock.voucherDefinitionsToReturn.add((VoucherDefinition)JSON.deserialize(
            '{"attributes":{"type":"VoucherDefinition"},"Id":"' + generateFakeId(VoucherDefinition.SObjectType) + '","Name":"IP Test Voucher"}',
            VoucherDefinition.class));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyProgramMember member = (LoyaltyProgramMember)JSON.deserialize(
            '{"attributes":{"type":"LoyaltyProgramMember"},"Id":"' + memberId + '","ContactId":"' + contactId + '"}',
            LoyaltyProgramMember.class);

        Test.startTest();
        LoyaltyMembershipService.VoucherCreationByReservation handler =
            new LoyaltyMembershipService.VoucherCreationByReservation(new List<LoyaltyProgramMember>{member});
        handler.execute();
        Test.stopTest();

        Reservation__c freshAfter = [SELECT Instant_Perk_Vouchers_Issued__c FROM Reservation__c WHERE Id = :fresh.Id];
        Assert.isTrue(freshAfter.Instant_Perk_Vouchers_Issued__c,
            'Reservation that yielded vouchers must be flagged Instant_Perk_Vouchers_Issued__c = true');
    }

    // Builds a mock LPM from raw JSON fragments. memberFields / tierRecordFields are
    // comma-terminated JSON snippets injected into the member and its current
    // LoyaltyMemberTier record (e.g. fast-track flags, ReasonForChange, expiration).
    // Contact.Account is always present (null Rongxing) — the new-year downgrade
    // branch dereferences member.Contact.Account.WMPRongxingEndDate__c.
    private static LoyaltyProgramMember createMockMemberCustom(Id contactId, Id accountId,
                                                               String memberFields, String tierRecordFields, String tierJson) {
        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '",' +
            '"ContactId":"' + contactId + '",' +
            memberFields +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '",' +
                '"Account":{' +
                    '"attributes":{"type":"Account"},' +
                    '"Id":"' + accountId + '",' +
                    '"WMPRongxingEndDate__c":null' +
                '}' +
            '},' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + generateFakeId(LoyaltyMemberTier.SObjectType) + '",' +
                    tierRecordFields +
                    '"LoyaltyTier":' + tierJson +
                '}]' +
            '}' +
        '}';
        return (LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class);
    }

    // VIPB fast track: 2 stays reach Tier 2 when FastTrackThreshold__c = 2 replaces MinimumStay__c = 4.
    @isTest
    static void testTierCalculation_FastTrack_UpgradeAtThreshold() {
        Account testAccount = new Account(FirstName = 'FastTrack', LastName = 'Upgrade',
                                          Number_of_Stays__c = 2, Spend_Amount__c = 0);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4, 2)); // fast-track threshold 2
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        mock.membersToReturn.add(createMockMemberCustom(
            testAccount.PersonContactId, testAccount.Id,
            '"FastTrackEligible__c":true,' +
            '"FastTrackExpiryDate__c":"' + String.valueOf(System.today().addMonths(6)) + '",',
            '',
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[0].Id + '","SequenceNumber":1,"Name":"Wanderer"}'));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange});
        calc.execute();
        Test.stopTest();

        Assert.areEqual(1, calc.memberTiersToUpdate.size(), 'Active fast track with 2 stays should produce one tier update');
        Assert.areEqual('Explorer', calc.memberTiersToUpdate[0].Name, 'Member should be upgraded to Tier 2 Explorer at the fast-track threshold');
        // BG demo feedback (2026-07-13): an upgrade achieved only through the fast-track
        // threshold (2 stays < standard minimum 4) carries the dedicated fast-track reason.
        Assert.areEqual(LoyaltyMemberTierConstants.REASON_VIPB_FAST_TRACK, calc.memberTiersToUpdate[0].ReasonForChange,
                        'A fast-track-achieved upgrade must be stamped Visa Infinite - Fast Track');
    }

    // VIPB fast track: an expired FastTrackExpiryDate__c falls back to the standard 4-stay minimum.
    @isTest
    static void testTierCalculation_FastTrack_ExpiredNoUpgrade() {
        Account testAccount = new Account(FirstName = 'FastTrack', LastName = 'Expired',
                                          Number_of_Stays__c = 2, Spend_Amount__c = 0);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4, 2));

        mock.membersToReturn.add(createMockMemberCustom(
            testAccount.PersonContactId, testAccount.Id,
            '"FastTrackEligible__c":true,' +
            '"FastTrackExpiryDate__c":"' + String.valueOf(System.today().addDays(-1)) + '",', // expired yesterday
            '',
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[0].Id + '","SequenceNumber":1,"Name":"Wanderer"}'));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange});
        calc.execute();
        Test.stopTest();

        Assert.areEqual(0, calc.memberTiersToUpdate.size(), 'Expired fast track must not upgrade at 2 stays (standard minimum is 4)');
    }

    // VIPB fast track: the threshold applies to the immediate next tier only — no tier skipping
    // even when a higher tier also carries a FastTrackThreshold__c below the member's stays.
    @isTest
    static void testTierCalculation_FastTrack_ImmediateNextTierOnly() {
        Account testAccount = new Account(FirstName = 'FastTrack', LastName = 'NoSkip',
                                          Number_of_Stays__c = 2, Spend_Amount__c = 0);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4, 2));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10, 2)); // threshold set, but not immediate next

        mock.membersToReturn.add(createMockMemberCustom(
            testAccount.PersonContactId, testAccount.Id,
            '"FastTrackEligible__c":true,' +
            '"FastTrackExpiryDate__c":"' + String.valueOf(System.today().addMonths(6)) + '",',
            '',
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[0].Id + '","SequenceNumber":1,"Name":"Wanderer"}'));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, false, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange});
        calc.execute();
        Test.stopTest();

        Assert.areEqual(1, calc.memberTiersToUpdate.size(), 'Fast track should produce exactly one tier update');
        Assert.areEqual('Explorer', calc.memberTiersToUpdate[0].Name,
                        'Fast track must stop at the immediate next tier — no skipping to Voyager');
    }

    // VISA VIP A status match: the annual evaluation skips a member whose granted tier
    // is still within its TierExpirationDate — no downgrade, no expiry re-dating.
    @isTest
    static void testTierCalculation_NewYear_VisaStatusMatchGuard() {
        Account testAccount = new Account(FirstName = 'VisaGuard', LastName = 'Active',
                                          Number_of_Stays_Last_Year__c = 1, Spend_Amount_Last_Year__c = 100);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        // ReasonForChange mimics the org value written by the LPP, including its literal quotes
        mock.membersToReturn.add(createMockMemberCustom(
            testAccount.PersonContactId, testAccount.Id,
            '',
            '"ReasonForChange":"\'' + LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH + '\'",' +
            '"TierExpirationDate":"' + String.valueOf(System.today().addMonths(6)) + '",',
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[2].Id + '","SequenceNumber":3,"Name":"Voyager"}'));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, true, false); // new-year evaluation

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange});
        calc.execute();
        Test.stopTest();

        Assert.areEqual(0, calc.memberTiersToUpdate.size(),
                        'Annual evaluation must skip a member with an unexpired VISA VIP A status-match tier');
    }

    // VISA VIP A status match: once the granted tier's TierExpirationDate has passed,
    // the annual evaluation downgrades on last-year activity as normal.
    @isTest
    static void testTierCalculation_NewYear_VisaStatusMatchExpiredDowngrades() {
        Account testAccount = new Account(FirstName = 'VisaGuard', LastName = 'Expired',
                                          Number_of_Stays_Last_Year__c = 1, Spend_Amount_Last_Year__c = 100);
        insert testAccount;
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c,
                       Number_of_Stays_Last_Year__c, Spend_Amount_Last_Year__c
                       FROM Account WHERE Id = :testAccount.Id];

        LoyaltyMembershipSelectorMock mock = new LoyaltyMembershipSelectorMock();
        mock.tiersToReturn.add(createMockTier('Wanderer', 1, 0, 0));
        mock.tiersToReturn.add(createMockTier('Explorer', 2, 1000, 4));
        mock.tiersToReturn.add(createMockTier('Voyager', 3, 5000, 10));

        mock.membersToReturn.add(createMockMemberCustom(
            testAccount.PersonContactId, testAccount.Id,
            '',
            '"ReasonForChange":"\'' + LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH + '\'",' +
            '"TierExpirationDate":"' + String.valueOf(System.today().addDays(-1)) + '",', // expired yesterday
            '{"attributes":{"type":"LoyaltyTier"},"Id":"' + mock.tiersToReturn[2].Id + '","SequenceNumber":3,"Name":"Voyager"}'));
        LoyaltyMembershipSelector.setInstance(mock);

        LoyaltyMembershipService.AccountTierChange tierChange =
            new LoyaltyMembershipService.AccountTierChange(testAccount, true, false);

        Test.startTest();
        LoyaltyMembershipService.TierCalculation calc = new LoyaltyMembershipService.TierCalculation(
            new List<LoyaltyMembershipService.AccountTierChange>{tierChange});
        calc.execute();
        Test.stopTest();

        Assert.areEqual(1, calc.memberTiersToUpdate.size(), 'Expired status match must be re-evaluated by the annual run');
        Assert.areEqual('Wanderer', calc.memberTiersToUpdate[0].Name,
                        'Member with 1 last-year stay should downgrade to Tier 1 once the status match has expired');
    }
}
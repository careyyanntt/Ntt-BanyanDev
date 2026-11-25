@isTest
public class LoyaltyMemberTierTriggerHandlerTest {

    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock{
        public List<LoyaltyProgramMember> memberList = new List<LoyaltyProgramMember>();
        public List<LoyaltyTier> tierList = new List<LoyaltyTier>();
        public List<LoyaltyTierBenefit> tierBenefitList = new List<LoyaltyTierBenefit>();
        public List<VoucherDefinition> voucherDefinitionList = new List<VoucherDefinition>();

        public override List<LoyaltyProgramMember> selectLoyaltyProgramMemberByIds(Set<Id> memberIds){
            List<LoyaltyProgramMember> result = new List<LoyaltyProgramMember>();
            for(LoyaltyProgramMember member : memberList) {
                if(memberIds.contains(member.Id)) {
                    result.add(member);
                }
            }
            return result;
        }

        public override List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds){
            List<LoyaltyTier> result = new List<LoyaltyTier>();
            for(LoyaltyTier tier : tierList) {
                if(tierIds.contains(tier.Id)) {
                    result.add(tier);
                }
            }
            return result;
        }

        public override List<LoyaltyTier> selectLoyaltyTierWithBANYAN(){
            return tierList;
        }

        public override List<LoyaltyTierBenefit> selectAllTierBenefit(){
            return tierBenefitList;
        }

        public override List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames){
            return voucherDefinitionList;
        }
    }

    // Helper method to create mock LoyaltyProgramMember
    private static LoyaltyProgramMember createMockMember(Id memberId, Id contactId) {
        LoyaltyProgramMember member = new LoyaltyProgramMember();
        member.Id = memberId;
        member.ContactId = contactId;
        return member;
    }

    // Helper method to create mock LoyaltyTier
    private static LoyaltyTier createMockTier(Id tierId, String apiName) {
        LoyaltyTier tier = new LoyaltyTier();
        tier.Id = tierId;
        tier.APIName__c = apiName;
        return tier;
    }

    // Helper method to create mock LoyaltyMemberTier
    private static LoyaltyMemberTier createMockMemberTier(
        Id memberId,
        Id tierId,
        Date tierExpirationDate
    ) {
        LoyaltyMemberTier memberTier = new LoyaltyMemberTier();
        memberTier.LoyaltyMemberId = memberId;
        memberTier.LoyaltyTierId = tierId;
        memberTier.TierExpirationDate = tierExpirationDate;
        memberTier.EffectiveDate = System.today();
        return memberTier;
    }

    @isTest
    static void testStampContactIdOnBeforeInsert() {
        // Setup mock data
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id contactId = SObjectUtil.getMockUpSObjectId('Contact', '1');
        Id tierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(memberId, contactId));
        mockSelector.tierList.add(createMockTier(tierId, 'GOLD'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create member tier for insert
        LoyaltyMemberTier memberTier = createMockMemberTier(
            memberId,
            tierId,
            System.today().addYears(1)
        );

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.stampContactId();
        Test.stopTest();

        // Verify
        System.assertEquals(contactId, memberTier.Contact__c,
            'Contact__c should be stamped with the member\'s ContactId');
    }

    @isTest
    static void testStampContactIdWithNonexistentMember() {
        // Setup with empty mock data (member doesn't exist)
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id tierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.tierList.add(createMockTier(tierId, 'GOLD'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create member tier for insert
        LoyaltyMemberTier memberTier = createMockMemberTier(
            memberId,
            tierId,
            System.today().addYears(1)
        );

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.stampContactId();
        Test.stopTest();

        // Verify - Contact__c should be null since member doesn't exist in mock
        System.assertEquals(null, memberTier.Contact__c,
            'Contact__c should be null when member is not found');
    }

    @isTest
    static void testStampPreviousTierAPIOnBeforeUpdate() {
        // Setup mock data
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id contactId = SObjectUtil.getMockUpSObjectId('Contact', '1');
        Id oldTierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Id newTierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '2');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(memberId, contactId));
        mockSelector.tierList.add(createMockTier(oldTierId, 'GOLD'));
        mockSelector.tierList.add(createMockTier(newTierId, 'PLATINUM'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create old and new member tier for update
        Id memberTierId = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');

        LoyaltyMemberTier oldMemberTier = createMockMemberTier(
            memberId,
            oldTierId,
            System.today().addYears(1)
        );
        oldMemberTier.Id = memberTierId;

        LoyaltyMemberTier newMemberTier = createMockMemberTier(
            memberId,
            newTierId,
            System.today().addYears(1)
        );
        newMemberTier.Id = memberTierId;

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ newMemberTier };
        handler.oldRecords = new List<LoyaltyMemberTier>{ oldMemberTier };
        handler.oldMap = new Map<Id, LoyaltyMemberTier>{ oldMemberTier.Id => oldMemberTier };
        handler.stampPreviousTierAPI();
        Test.stopTest();

    }

    @isTest
    static void testStampExpectedTierExpirationDate() {
        // Setup mock data
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id contactId = SObjectUtil.getMockUpSObjectId('Contact', '1');
        Id tierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Date tierExpirationDate = System.today().addMonths(6);

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(memberId, contactId));
        mockSelector.tierList.add(createMockTier(tierId, 'GOLD'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create member tier for update
        LoyaltyMemberTier memberTier = createMockMemberTier(
            memberId,
            tierId,
            tierExpirationDate
        );
        memberTier.Id = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.stampExpectedTierExpiration();
        Test.stopTest();

        // Verify
        Date expectedDate = tierExpirationDate.addYears(1);
        System.assertEquals(expectedDate, memberTier.ExpectedTierExpirationDate__c,
            'ExpectedTierExpirationDate__c should be set to TierExpirationDate + 1 year');
    }

    @isTest
    static void testExpectedTierExpirationDateNotOverwritten() {
        // Setup mock data
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id contactId = SObjectUtil.getMockUpSObjectId('Contact', '1');
        Id tierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Date tierExpirationDate = System.today().addMonths(6);
        Date existingExpirationDate = System.today().addYears(2);

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(memberId, contactId));
        mockSelector.tierList.add(createMockTier(tierId, 'GOLD'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create member tier with existing ExpectedTierExpirationDate
        LoyaltyMemberTier memberTier = createMockMemberTier(
            memberId,
            tierId,
            tierExpirationDate
        );
        memberTier.Id = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        memberTier.ExpectedTierExpirationDate__c = existingExpirationDate;

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.stampExpectedTierExpiration();
        Test.stopTest();

        // Verify - should not overwrite existing date
        System.assertEquals(existingExpirationDate, memberTier.ExpectedTierExpirationDate__c,
            'ExpectedTierExpirationDate__c should not be overwritten if already set');
    }

    // BG demo feedback (2026-07-13): a status-matched tier expires on the last day of
    // NEXT year, overriding the Anniversary grant+1yr default written by the LPP.
    @isTest
    static void testStampVisaStatusMatchTierExpiration_SetsLastDayOfNextYear() {
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id tierId   = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');

        LoyaltyMemberTier memberTier = createMockMemberTier(memberId, tierId, System.today().addYears(1));
        memberTier.Id = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        // Org rows carry literal quotes around the LPP-written value
        memberTier.ReasonForChange = '"' + LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH + '"';

        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.oldMap = null; // insert path
        handler.stampVisaStatusMatchTierExpiration();
        Test.stopTest();

        Date lastDayOfNextYear = Date.newInstance(System.today().year() + 2, 1, 1).addDays(-1);
        Assert.areEqual(lastDayOfNextYear, memberTier.TierExpirationDate,
            'A status-matched tier must expire on the last day of NEXT year');
    }

    @isTest
    static void testStampVisaStatusMatchTierExpiration_LeavesOtherReasonsAlone() {
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id tierId   = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Date originalExpiration = System.today().addMonths(6);

        LoyaltyMemberTier memberTier = createMockMemberTier(memberId, tierId, originalExpiration);
        memberTier.Id = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        memberTier.ReasonForChange = LoyaltyMemberTierConstants.REASON_PAST_ACTIVITIES;

        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier };
        handler.oldMap = null;
        handler.stampVisaStatusMatchTierExpiration();
        Test.stopTest();

        Assert.areEqual(originalExpiration, memberTier.TierExpirationDate,
            'Non-status-match tier changes must keep their own expiration date');
    }

    @isTest
    static void testStampVisaStatusMatchTierExpiration_UnrelatedUpdateNotRestamped() {
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id tierId   = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Id rowId    = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        Date evaluationExpiration = Date.newInstance(System.today().year(), 12, 31);
        String statusMatchReason = '"' + LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH + '"';

        // Same tier, same reason — e.g. the annual evaluation re-dating an EXPIRED
        // status-match row back to standard year-end. Must NOT be overridden.
        LoyaltyMemberTier oldRow = createMockMemberTier(memberId, tierId, System.today().addDays(-1));
        oldRow.Id = rowId;
        oldRow.ReasonForChange = statusMatchReason;

        LoyaltyMemberTier newRow = createMockMemberTier(memberId, tierId, evaluationExpiration);
        newRow.Id = rowId;
        newRow.ReasonForChange = statusMatchReason;

        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ newRow };
        handler.oldMap = new Map<Id, LoyaltyMemberTier>{ rowId => oldRow };
        handler.stampVisaStatusMatchTierExpiration();
        Test.stopTest();

        Assert.areEqual(evaluationExpiration, newRow.TierExpirationDate,
            'An update that changes neither tier nor reason must not be re-stamped');
    }

    @isTest
    static void testMultipleMemberTiersProcessing() {
        // Setup mock data for multiple member tiers
        Id memberId1 = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id contactId1 = SObjectUtil.getMockUpSObjectId('Contact', '1');
        Id memberId2 = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '2');
        Id contactId2 = SObjectUtil.getMockUpSObjectId('Contact', '2');
        Id tierId = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(memberId1, contactId1));
        mockSelector.memberList.add(createMockMember(memberId2, contactId2));
        mockSelector.tierList.add(createMockTier(tierId, 'GOLD'));

        LoyaltyMembershipSelector.setInstance(mockSelector);

        // Create multiple member tiers
        LoyaltyMemberTier memberTier1 = createMockMemberTier(
            memberId1,
            tierId,
            System.today().addYears(1)
        );

        LoyaltyMemberTier memberTier2 = createMockMemberTier(
            memberId2,
            tierId,
            System.today().addYears(1)
        );

        // Execute
        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ memberTier1, memberTier2 };
        handler.stampContactId();
        Test.stopTest();

        // Verify both member tiers were processed correctly
        System.assertEquals(contactId1, memberTier1.Contact__c,
            'First member tier should have correct contact');
        System.assertEquals(contactId2, memberTier2.Contact__c,
            'Second member tier should have correct contact');
    }

    // Builds a LoyaltyTierBenefit with read-only Benefit relationship fields via JSON —
    // one Fixed voucher of the given definition name, IssueBy MemberAccumulative.
    private static LoyaltyTierBenefit buildMockTierBenefit(Id tierId, String voucherName) {
        return (LoyaltyTierBenefit) JSON.deserialize(
            '{"attributes":{"type":"LoyaltyTierBenefit"},' +
            '"LoyaltyTierId":"' + tierId + '",' +
            '"Benefit":{"attributes":{"type":"Benefit"},' +
            '"IssueBy__c":"MemberAccumulative",' +
            '"VoucherName__c":"' + voucherName + '",' +
            '"NoOfVoucherType__c":"Fixed",' +
            '"NoOfVoucherFixed__c":1}}',
            LoyaltyTierBenefit.class
        );
    }

    // VISA VIP A status match to Tier 3 must issue the accumulative tier vouchers for
    // every tier crossed (2 and 3) — same outcome as an organic upgrade (BG 2026-07-10).
    @isTest
    static void testIssueVisaStatusMatchTierVouchers_IssuesForCrossedTiers() {
        Contact testContact = new Contact(LastName = 'StatusMatch');
        insert testContact;
        LoyaltyProgram testProgram = new LoyaltyProgram(Name = 'Test Program');
        insert testProgram;
        LoyaltyProgramMember testMember = new LoyaltyProgramMember(
            ContactId = testContact.Id, MemberStatus = 'Active', MembershipNumber = 'TIER-001',
            EnrollmentDate = System.today(), ProgramId = testProgram.Id
        );
        insert testMember;
        VoucherDefinition tierVoucherDef = new VoucherDefinition(
            Name = 'Tier Voucher Def', CodePrefix = 'TIERV', CodeSuffix = '',
            AutogeneratedCodeLength = 9, EffectiveDate = System.today(), Type = 'FixedValue',
            ExpirationType = 'Period', ExpirationPeriod = 12, ExpirationPeriodUnit = 'Months',
            FaceValue = 1
        );
        insert tierVoucherDef;

        Id tier1Id = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Id tier2Id = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '2');
        Id tier3Id = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '3');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        mockSelector.memberList.add(createMockMember(testMember.Id, testContact.Id));
        mockSelector.tierList.add(new LoyaltyTier(Id = tier1Id, SequenceNumber = 1));
        mockSelector.tierList.add(new LoyaltyTier(Id = tier2Id, SequenceNumber = 2));
        mockSelector.tierList.add(new LoyaltyTier(Id = tier3Id, SequenceNumber = 3));
        mockSelector.tierBenefitList.add(buildMockTierBenefit(tier2Id, 'Tier Voucher Def'));
        mockSelector.tierBenefitList.add(buildMockTierBenefit(tier3Id, 'Tier Voucher Def'));
        mockSelector.voucherDefinitionList.add(tierVoucherDef);
        LoyaltyMembershipSelector.setInstance(mockSelector);

        Id memberTierId = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        LoyaltyMemberTier oldMemberTier = createMockMemberTier(testMember.Id, tier1Id, System.today().addYears(1));
        oldMemberTier.Id = memberTierId;
        LoyaltyMemberTier newMemberTier = createMockMemberTier(testMember.Id, tier3Id, System.today().addYears(1));
        newMemberTier.Id = memberTierId;
        // Same quote artifact the LPP writes around the value
        newMemberTier.ReasonForChange = '"' + LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH + '"';

        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ newMemberTier };
        handler.oldMap = new Map<Id, LoyaltyMemberTier>{ memberTierId => oldMemberTier };
        handler.issueVisaStatusMatchTierVouchers();
        Test.stopTest();

        List<Voucher> issued = [SELECT Id, LoyaltyProgramMemberId, VoucherDefinitionId FROM Voucher WHERE LoyaltyProgramMemberId = :testMember.Id];
        Assert.areEqual(2, issued.size(), 'One voucher per crossed tier (2 and 3) should be issued');
        for (Voucher v : issued) {
            Assert.areEqual(tierVoucherDef.Id, v.VoucherDefinitionId, 'Vouchers should use the tier benefit definition');
        }
    }

    // A tier change WITHOUT the status-match reason must issue nothing here — organic
    // upgrades get their vouchers from the AccountTriggerHandler stay/spend path.
    @isTest
    static void testIssueVisaStatusMatchTierVouchers_IgnoresOrganicChanges() {
        Id memberId = SObjectUtil.getMockUpSObjectId('LoyaltyProgramMember', '1');
        Id tier1Id  = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '1');
        Id tier2Id  = SObjectUtil.getMockUpSObjectId('LoyaltyTier', '2');

        LoyaltyMembershipSelectorMock mockSelector = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(mockSelector);

        Id memberTierId = SObjectUtil.getMockUpSObjectId('LoyaltyMemberTier', '1');
        LoyaltyMemberTier oldMemberTier = createMockMemberTier(memberId, tier1Id, System.today().addYears(1));
        oldMemberTier.Id = memberTierId;
        LoyaltyMemberTier newMemberTier = createMockMemberTier(memberId, tier2Id, System.today().addYears(1));
        newMemberTier.Id = memberTierId;
        newMemberTier.ReasonForChange = LoyaltyMemberTierConstants.REASON_PAST_ACTIVITIES;

        Test.startTest();
        LoyaltyMemberTierTriggerHandler handler = new LoyaltyMemberTierTriggerHandler();
        handler.newRecords = new List<LoyaltyMemberTier>{ newMemberTier };
        handler.oldMap = new Map<Id, LoyaltyMemberTier>{ memberTierId => oldMemberTier };
        handler.issueVisaStatusMatchTierVouchers();
        Test.stopTest();

        Assert.areEqual(0, [SELECT COUNT() FROM Voucher], 'Organic tier changes must not issue vouchers from this path');
    }

    @isTest
    static void testInsertLoyaltyMemberTierWithTrigger() {
        // Create test data with actual database records
    
        Contact testContact = new Contact(
            FirstName = 'Test',
            LastName = 'Contact',
            Email = 'test@example.com'
        );
        insert testContact;

        LoyaltyProgram loyaltyProgram = new LoyaltyProgram(
            Name = 'Test Program'
        );
        insert loyaltyProgram;

        LoyaltyProgramMember loyaltyMember = new LoyaltyProgramMember(
            ContactId = testContact.Id,
            EnrollmentDate = System.today(),
            ProgramId = loyaltyProgram.Id,
            MembershipNumber = '1234'
        );
        insert loyaltyMember;

        LoyaltyTierGroup tierGroup = new LoyaltyTierGroup(
            Name = 'Test Tier Group',
            LoyaltyProgramId = loyaltyProgram.Id,
            TierPeriodUnit = 'Years', 
            TierPeriodQuantity = 1,
            TierModel = 'Anniversary',
            ExtendExpiration = 'None',
            QpResetFrequency = 99,
            QpResetPeriod = 'Years'
        );
        insert tierGroup;

        LoyaltyTier loyaltyTier = new LoyaltyTier(
            Name = 'Gold Tier',
            APIName__c = 'GOLD',
            LoyaltyTierGroupId = tierGroup.Id,
            SequenceNumber = 1
        );
        insert loyaltyTier;

        TriggerActivation.getInstance().isRunTrigger = true; 
        TriggerActivation.getInstance().MEMBERTIER_TRIGGER.isRun = true;
        // Execute - Insert LoyaltyMemberTier through trigger
        Test.startTest();
        LoyaltyMemberTier memberTier = new LoyaltyMemberTier(
            Name = 'Test Member Tier',
            LoyaltyMemberId = loyaltyMember.Id,
            LoyaltyTierId = loyaltyTier.Id,
            EffectiveDate = System.today(),
            TierExpirationDate = System.today().addYears(1)
        );
        insert memberTier;
        Test.stopTest();

    }

}
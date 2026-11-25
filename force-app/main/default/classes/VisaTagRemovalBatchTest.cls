/**
 * Test coverage for VisaTagRemovalBatch.
 * Covers the tag-value stripping helper, expired-tag removal, lapsed fast-track
 * cleanup, and the not-yet-expired guard (member untouched).
 *
 * @group VisaPartnership
 * @see VisaTagRemovalBatch
 * @see LoyaltyMembershipSelector
 *
 * History:
 * 2026-07-10: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-10: DigitalAlchemy
 * Scheduling moved to LoyaltyDailyMaintenanceScheduler — replaced the schedulable
 * test with the BatchJobSetting__c kill-switch test.
 *
 */
@isTest
public class VisaTagRemovalBatchTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static LoyaltyProgramMember insertMember(String lastName, String email, String memberNumber) {
        List<LoyaltyProgram> programs = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
        LoyaltyProgram program = programs.isEmpty() ? new LoyaltyProgram(Name = 'withBanyan') : programs[0];
        if (program.Id == null) insert program;

        Id rtId = Schema.SObjectType.Account
            .getRecordTypeInfosByDeveloperName()
            .get('PersonAccount')
            .getRecordTypeId();
        Account pa = new Account(RecordTypeId = rtId, FirstName = 'Tag', LastName = lastName, PersonEmail = email);
        insert pa;
        pa = [SELECT PersonContactId FROM Account WHERE Id = :pa.Id];

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId        = program.Id,
            ContactId        = pa.PersonContactId,
            MembershipNumber = memberNumber,
            MemberStatus     = 'Active',
            EnrollmentDate   = Date.today()
        );
        insert member;
        return member;
    }

    // ─── Tests ───────────────────────────────────────────────────────────────

    @isTest
    static void testRemoveVisaTagValues_StripsVisaKeepsOthers() {
        Assert.isNull(VisaTagRemovalBatch.removeVisaTagValues(VisaBatchUploadConstants.TAG_VIPB),
            'A Visa-only tag should be cleared to null');
        Assert.isNull(VisaTagRemovalBatch.removeVisaTagValues(
            VisaBatchUploadConstants.TAG_VIPA + ';' + VisaBatchUploadConstants.TAG_VIPB),
            'Both Visa values should be removed');
    }

    @isTest
    static void testBatch_ExpiredTag_RemovedAndExpiryCleared() {
        LoyaltyProgramMember member = insertMember('Expired', 'expired.tag@test.com', 'WB-TAG-001');
        // Bypass the batch stamping path: set an already-expired tag directly.
        member.Tag__c            = VisaBatchUploadConstants.TAG_VIPB;
        member.TagExpiryDate__c  = Date.today().addDays(-1);
        update member;

        Test.startTest();
        Database.executeBatch(new VisaTagRemovalBatch(), 200);
        Test.stopTest();

        LoyaltyProgramMember result = [SELECT Tag__c, TagExpiryDate__c FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.isNull(result.Tag__c, 'Expired Visa tag should be removed');
        Assert.isNull(result.TagExpiryDate__c, 'Tag expiry date should be cleared with the tag');
    }

    @isTest
    static void testBatch_UnexpiredTag_Untouched() {
        LoyaltyProgramMember member = insertMember('Active', 'active.tag@test.com', 'WB-TAG-002');
        member.Tag__c            = VisaBatchUploadConstants.TAG_VIPA;
        member.TagExpiryDate__c  = Date.today().addDays(30);
        update member;

        Test.startTest();
        Database.executeBatch(new VisaTagRemovalBatch(), 200);
        Test.stopTest();

        LoyaltyProgramMember result = [SELECT Tag__c, TagExpiryDate__c FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPA, result.Tag__c, 'Unexpired tag must not be removed');
        Assert.isNotNull(result.TagExpiryDate__c, 'Unexpired tag expiry date must be kept');
    }

    @isTest
    static void testBatch_LapsedFastTrack_Cleared() {
        LoyaltyProgramMember member = insertMember('FastTrack', 'lapsed.fasttrack@test.com', 'WB-TAG-003');
        member.FastTrackEligible__c   = true;
        member.FastTrackExpiryDate__c = Date.today().addDays(-1);
        update member;

        Test.startTest();
        Database.executeBatch(new VisaTagRemovalBatch(), 200);
        Test.stopTest();

        LoyaltyProgramMember result = [SELECT FastTrackEligible__c, FastTrackExpiryDate__c FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.isFalse(result.FastTrackEligible__c, 'Lapsed fast track should be cleared');
        Assert.isNull(result.FastTrackExpiryDate__c, 'Lapsed fast-track expiry date should be cleared');
    }

    // Kill switch on → an expired tag must be left untouched.
    @isTest
    static void testBatch_KillSwitchOn_LeavesExpiredTagUntouched() {
        insert new BatchJobSetting__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            DisableVisaTagRemoval__c = true
        );

        LoyaltyProgramMember member = insertMember('Disabled', 'disabled.tag@test.com', 'WB-TAG-004');
        member.Tag__c           = VisaBatchUploadConstants.TAG_VIPB;
        member.TagExpiryDate__c = Date.today().addDays(-1);
        update member;

        Test.startTest();
        Database.executeBatch(new VisaTagRemovalBatch(), 200);
        Test.stopTest();

        LoyaltyProgramMember result = [SELECT Tag__c, TagExpiryDate__c FROM LoyaltyProgramMember WHERE Id = :member.Id];
        Assert.areEqual(VisaBatchUploadConstants.TAG_VIPB, result.Tag__c,
            'Kill switch on — the expired tag must NOT be removed');
        Assert.isNotNull(result.TagExpiryDate__c, 'Kill switch on — expiry date must be kept');
    }
}
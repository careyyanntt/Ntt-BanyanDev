/**
 * Test coverage for VisaBatchUploadController.
 * Covers the upload summary DTO, the triggerBatch happy path (status flip, job id
 * stamping), the same-upload status guards, and the cross-upload concurrency guard
 * backed by AsyncApexJobSelector (mocked — AsyncApexJob rows cannot be inserted).
 *
 * @group VisaPartnership
 * @see VisaBatchUploadController
 * @see AsyncApexJobSelector
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-07-03: DigitalAlchemy
 * Initial version — added alongside the cross-upload concurrency guard.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: getUploadSummary no longer returns a flat cap/issuedCount/
 * remainingSlots keyed off upload.VoucherType__c (which can now be 'Mixed') — it returns
 * capBreakdown, one entry per cardholder type actually present among the upload's line
 * items. testGetUploadSummary_ReturnsDto now inserts a line item so capBreakdown has
 * something to report; added testGetUploadSummary_ReturnsOneCapEntryPerType for the
 * mixed-upload case (two line items, two types, two capBreakdown entries).
 *
 * 2026-08-20: DigitalAlchemy
 * Added testGetUploadSummary_LegacyLongFormType_ResolvesToCorrectCap — every existing
 * VisaBatchUpload__c/line item in every org still carries the pre-2026-08-03 long-form
 * CardholderType__c, and selectDistinctCardholderTypesByUploadId passes that raw value
 * straight through, so the Program Capacity Status panel was silently showing VIPB's cap
 * for VIPA uploads (and vice versa) on every existing record. No prior test used the
 * legacy value, only the current short-code constant, which is why it shipped undetected.
 *
 */
@isTest
public class VisaBatchUploadControllerTest {

    // ─── Setup ───────────────────────────────────────────────────────────────

    @TestSetup
    static void setup() {
        insert new VisaBatchUpload__c(
            BatchReference__c = 'TEST-VISA-CTRL-001',
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
    }

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUpload__c getUpload() {
        return [SELECT Id, Status__c, VoucherType__c FROM VisaBatchUpload__c LIMIT 1];
    }

    // ─── Tests: getUploadSummary ─────────────────────────────────────────────

    @isTest
    static void testGetUploadSummary_ReturnsDto() {
        VisaBatchUpload__c upload = getUpload();
        insert new VisaBatchUploadLineItem__c(
            VisaBatchUpload__c = upload.Id,
            BatchReference__c  = 'TEST-VISA-CTRL-001',
            Email__c           = 'summary.vipa@test.com',
            CardholderType__c  = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            Status__c          = VisaBatchUploadConstants.LINE_STATUS_PENDING
        );

        Test.startTest();
        VisaBatchUploadController.UploadSummary summary =
            VisaBatchUploadController.getUploadSummary(upload.Id);
        Test.stopTest();

        Assert.areEqual(upload.Id, summary.uploadId, 'DTO should carry the upload Id');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, summary.voucherType, 'DTO should carry the voucher type');
        Assert.areEqual(1, summary.capBreakdown.size(), 'One cap entry should be returned for the one type present');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, summary.capBreakdown[0].voucherType, 'Cap entry should identify VIPA');
        Assert.areEqual(VisaBatchUploadConstants.VIPA_CAP, summary.capBreakdown[0].cap, 'VIPA cap should be used for a VIPA row');
        Assert.areEqual(0, summary.capBreakdown[0].issuedCount, 'No vouchers exist in test context');
        Assert.areEqual(VisaBatchUploadConstants.VIPA_CAP, summary.capBreakdown[0].remainingSlots, 'Remaining should equal cap when nothing is issued');
    }

    // Single-record consolidation: a Mixed upload (line items of both types) should
    // return TWO capBreakdown entries, one per type — not a single flat cap tied to the
    // parent's (now ambiguous) VoucherType__c.
    @isTest
    static void testGetUploadSummary_ReturnsOneCapEntryPerType() {
        VisaBatchUpload__c upload = getUpload();
        insert new List<VisaBatchUploadLineItem__c>{
            new VisaBatchUploadLineItem__c(
                VisaBatchUpload__c = upload.Id, BatchReference__c = 'TEST-VISA-CTRL-001',
                Email__c = 'summary.vipa2@test.com', CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
                Status__c = VisaBatchUploadConstants.LINE_STATUS_PENDING
            ),
            new VisaBatchUploadLineItem__c(
                VisaBatchUpload__c = upload.Id, BatchReference__c = 'TEST-VISA-CTRL-001',
                Email__c = 'summary.vipb@test.com', CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_B,
                Status__c = VisaBatchUploadConstants.LINE_STATUS_PENDING
            )
        };

        Test.startTest();
        VisaBatchUploadController.UploadSummary summary =
            VisaBatchUploadController.getUploadSummary(upload.Id);
        Test.stopTest();

        Assert.areEqual(2, summary.capBreakdown.size(), 'A Mixed upload should return two cap entries');
        Set<String> types = new Set<String>();
        for (VisaBatchUploadController.VoucherTypeSummary entry : summary.capBreakdown) {
            types.add(entry.voucherType);
        }
        Assert.isTrue(types.contains(VisaBatchUploadConstants.TYPE_VISA_VIP_A), 'VIPA entry should be present');
        Assert.isTrue(types.contains(VisaBatchUploadConstants.TYPE_VISA_VIP_B), 'VIPB entry should be present');
    }

    // Regression for the 2026-08-20 fix: a line item carrying the legacy long-form
    // CardholderType__c (what every historical row in every org actually has) must
    // resolve to VIPA's cap, not silently fall through to VIPB's.
    @isTest
    static void testGetUploadSummary_LegacyLongFormType_ResolvesToCorrectCap() {
        VisaBatchUpload__c upload = getUpload();
        insert new VisaBatchUploadLineItem__c(
            VisaBatchUpload__c = upload.Id, BatchReference__c = 'TEST-VISA-CTRL-001',
            Email__c = 'summary.legacy.vipa@test.com', CardholderType__c = VisaBatchUploadConstants.LEGACY_TYPE_VISA_VIP_A,
            Status__c = VisaBatchUploadConstants.LINE_STATUS_PENDING
        );

        Test.startTest();
        VisaBatchUploadController.UploadSummary summary =
            VisaBatchUploadController.getUploadSummary(upload.Id);
        Test.stopTest();

        Assert.areEqual(1, summary.capBreakdown.size(), 'One cap entry should be returned for the one legacy-typed line item');
        Assert.areEqual(VisaBatchUploadConstants.VIPA_CAP, summary.capBreakdown[0].cap,
            'Legacy long-form "VISA VIP A" must resolve to VIPA\'s cap, not fall through to VIPB\'s');
    }

    // ─── Tests: triggerBatch ─────────────────────────────────────────────────

    @isTest
    static void testTriggerBatch_HappyPath_FlipsStatusAndStampsJobId() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        // No mock: exercises the real AsyncApexJobSelectorImpl (no jobs in flight).
        String jobId = VisaBatchUploadController.triggerBatch(upload.Id);

        VisaBatchUpload__c mid = [
            SELECT Status__c, BatchJobId__c, ProcessedBy__c FROM VisaBatchUpload__c WHERE Id = :upload.Id
        ];
        Assert.isNotNull(jobId, 'triggerBatch should return the batch job Id');
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PROCESSING, mid.Status__c, 'Status should flip to Processing');
        Assert.areEqual(jobId, mid.BatchJobId__c, 'BatchJobId__c should be stamped with the job Id');
        Assert.areEqual(UserInfo.getUserId(), mid.ProcessedBy__c, 'ProcessedBy__c should be the current user');
        Test.stopTest();
    }

    @isTest
    static void testTriggerBatch_Blocked_WhenAlreadyProcessing() {
        VisaBatchUpload__c upload = getUpload();
        upload.Status__c = VisaBatchUploadConstants.STATUS_PROCESSING;
        update upload;

        Test.startTest();
        try {
            VisaBatchUploadController.triggerBatch(upload.Id);
            Assert.fail('triggerBatch should throw while the upload is already Processing');
        } catch (Exception ex) {
            Assert.isInstanceOfType(ex, AuraHandledException.class, 'Guard should surface an AuraHandledException');
        }
        Test.stopTest();
    }

    @isTest
    static void testTriggerBatch_Blocked_WhenComplete() {
        VisaBatchUpload__c upload = getUpload();
        upload.Status__c = VisaBatchUploadConstants.STATUS_COMPLETE;
        update upload;

        Test.startTest();
        try {
            VisaBatchUploadController.triggerBatch(upload.Id);
            Assert.fail('triggerBatch should throw when the upload is already Complete');
        } catch (Exception ex) {
            Assert.isInstanceOfType(ex, AuraHandledException.class, 'Guard should surface an AuraHandledException');
        }
        Test.stopTest();
    }

    @isTest
    static void testTriggerBatch_Blocked_WhenAnotherRunInFlight() {
        VisaBatchUpload__c upload = getUpload();
        // Simulate a concurrent VisaCardholderBatch run for a different upload.
        AsyncApexJobSelector.setInstance(new MockAsyncApexJobSelector(1));

        Test.startTest();
        try {
            VisaBatchUploadController.triggerBatch(upload.Id);
            Assert.fail('triggerBatch should throw while another VisaCardholderBatch run is in flight');
        } catch (Exception ex) {
            Assert.isInstanceOfType(ex, AuraHandledException.class, 'Cross-upload guard should surface an AuraHandledException');
        }
        Test.stopTest();

        VisaBatchUpload__c result = [SELECT Status__c FROM VisaBatchUpload__c WHERE Id = :upload.Id];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PENDING, result.Status__c, 'Blocked trigger must not flip the upload status');
    }

    // ─── Tests: batch progress ───────────────────────────────────────────────

    // An upload whose batch was never launched carries no job id. This is the VBU-0029 state:
    // the concurrency guard refused the run, so the record sat at Pending with nothing stamped.
    // It must read as "not running" rather than erroring, since that is what the record page
    // will be asked to render for it.
    @isTest
    static void getBatchProgress_UploadNeverStarted_ReportsNotRunning() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        VisaBatchProgressService.BatchProgress p = VisaBatchUploadController.getBatchProgress(upload.Id);
        Test.stopTest();

        Assert.isFalse(p.isRunning, 'An upload with no job id has nothing running');
        Assert.areEqual(0, p.itemsProcessed, 'Nothing can have been processed');
    }

    // The pre-upload check the CSV screen calls before letting someone choose a file.
    @isTest
    static void getInFlightBatchProgress_NothingRunning_ReportsNotRunning() {
        Test.startTest();
        VisaBatchProgressService.BatchProgress p = VisaBatchUploadController.getInFlightBatchProgress();
        Test.stopTest();

        Assert.isFalse(p.isRunning, 'No AsyncApexJob rows exist in test context, so nothing is in flight');
        Assert.areEqual(0, p.percentComplete, 'Nothing running is zero percent');
    }

    // A malformed upload id must surface as a handled Aura error rather than an unhandled
    // exception, since the record page passes whatever id it was opened with.
    @isTest
    static void getBatchProgress_BadUploadId_ThrowsHandled() {
        Boolean threw = false;
        Test.startTest();
        try {
            VisaBatchUploadController.getBatchProgress('001000000000000AAA');
        } catch (Exception e) {
            threw = true;
        }
        Test.stopTest();

        Assert.isTrue(threw, 'An id of the wrong object type must raise a handled error');
    }

    // ─── Mock: AsyncApexJobSelector ──────────────────────────────────────────

    private class MockAsyncApexJobSelector implements AsyncApexJobSelector.IAsyncApexJobSelector {
        private Integer inFlightCount;

        MockAsyncApexJobSelector(Integer inFlightCount) { this.inFlightCount = inFlightCount; }

        public Integer countInFlightBatchJobs(String apexClassName) { return inFlightCount; }
        public AsyncApexJob selectInFlightBatchJob(String apexClassName) { return null; }
        public AsyncApexJob selectBatchJobById(Id jobId) { return null; }
    }
}
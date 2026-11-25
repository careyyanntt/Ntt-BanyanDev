/**
 * Test coverage for VisaBatchUploadService (TD §20.2 guard-and-launch extraction).
 * Covers the happy path (status flip, ProcessedBy/BatchJobId stamping), the
 * same-upload status guards, the cross-upload concurrency guard (mocked
 * AsyncApexJobSelector — AsyncApexJob rows cannot be inserted), and input guards.
 *
 * @group VisaPartnership
 * @see VisaBatchUploadService
 * @see AsyncApexJobSelector
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-07-08: DigitalAlchemy
 * Initial version — extracted-service twin of the VisaBatchUploadControllerTest
 * trigger tests (the controller now delegates here).
 *
 * 2026-07-24: DigitalAlchemy
 * Added coverage for the suppressAlert overload used by the split-and-suffix
 * consolidated-file upload.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: removed shouldStartSuppressedBatch_WhenSuppressAlertOverloadUsed
 * — the suppressAlert overload it covered was removed (no sibling batch left to defer to).
 *
 * 2026-08-24: DigitalAlchemy
 * Added shouldUseSafeChunkSize — guard against BATCH_CHUNK_SIZE being casually raised
 * back up without re-validating the SOQL budget (docs/rca/visa-batch-chunk-size-soql-limit-rca.md:
 * empirically, ~17 fixed + ~25 SOQL/new-enrollee row means a chunk size above ~7 risks
 * exceeding the 200-query async ceiling in the 100%-new-enrollee worst case).
 *
 */
@isTest
public class VisaBatchUploadServiceTest {

    // ─── Setup ───────────────────────────────────────────────────────────────

    @TestSetup
    static void setup() {
        insert new VisaBatchUpload__c(
            BatchReference__c = 'TEST-VISA-SVC-001',
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
    }

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUpload__c getUpload() {
        return [SELECT Id, Status__c FROM VisaBatchUpload__c LIMIT 1];
    }

    // ─── Tests: startBatch ───────────────────────────────────────────────────

    @isTest
    static void shouldFlipStatusAndStampJobId_WhenGuardsPass() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        // No mock: exercises the real AsyncApexJobSelectorImpl (no jobs in flight).
        Id jobId = VisaBatchUploadService.startBatch(upload.Id);

        VisaBatchUpload__c mid = [
            SELECT Status__c, BatchJobId__c, ProcessedBy__c FROM VisaBatchUpload__c WHERE Id = :upload.Id
        ];
        Assert.isNotNull(jobId, 'startBatch should return the batch job Id');
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PROCESSING, mid.Status__c, 'Status should flip to Processing');
        Assert.areEqual(jobId, mid.BatchJobId__c, 'BatchJobId__c should be stamped with the job Id');
        Assert.areEqual(UserInfo.getUserId(), mid.ProcessedBy__c, 'ProcessedBy__c should be the current user');
        Test.stopTest();
    }

    @isTest
    static void shouldThrow_WhenAlreadyProcessing() {
        VisaBatchUpload__c upload = getUpload();
        upload.Status__c = VisaBatchUploadConstants.STATUS_PROCESSING;
        update upload;

        Test.startTest();
        try {
            VisaBatchUploadService.startBatch(upload.Id);
            Assert.fail('startBatch should throw while the upload is already Processing');
        } catch (VisaBatchUploadService.VisaBatchUploadServiceException ex) {
            Assert.areEqual(VisaBatchUploadConstants.ERROR_ALREADY_PROCESSING, ex.getMessage(),
                'Guard should surface the Processing error message');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrow_WhenComplete() {
        VisaBatchUpload__c upload = getUpload();
        upload.Status__c = VisaBatchUploadConstants.STATUS_COMPLETE;
        update upload;

        Test.startTest();
        try {
            VisaBatchUploadService.startBatch(upload.Id);
            Assert.fail('startBatch should throw when the upload is already Complete');
        } catch (VisaBatchUploadService.VisaBatchUploadServiceException ex) {
            Assert.areEqual(VisaBatchUploadConstants.ERROR_ALREADY_COMPLETE, ex.getMessage(),
                'Guard should surface the Complete error message');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrowAndNotFlipStatus_WhenAnotherRunInFlight() {
        VisaBatchUpload__c upload = getUpload();
        // Simulate a concurrent VisaCardholderBatch run for a different upload.
        AsyncApexJobSelector.setInstance(new MockAsyncApexJobSelector(1));

        Test.startTest();
        try {
            VisaBatchUploadService.startBatch(upload.Id);
            Assert.fail('startBatch should throw while another VisaCardholderBatch run is in flight');
        } catch (VisaBatchUploadService.VisaBatchUploadServiceException ex) {
            Assert.areEqual(VisaBatchUploadConstants.ERROR_BATCH_ALREADY_RUNNING, ex.getMessage(),
                'Cross-upload guard should surface the already-running error message');
        }
        Test.stopTest();

        VisaBatchUpload__c result = [SELECT Status__c FROM VisaBatchUpload__c WHERE Id = :upload.Id];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PENDING, result.Status__c,
            'Blocked launch must not flip the upload status');
    }

    @isTest
    static void shouldThrow_WhenUploadIdNull() {
        Test.startTest();
        try {
            VisaBatchUploadService.startBatch(null);
            Assert.fail('startBatch should throw when uploadId is null');
        } catch (VisaBatchUploadService.VisaBatchUploadServiceException ex) {
            Assert.isTrue(ex.getMessage().contains('required'), 'Null guard should state uploadId is required');
        }
        Test.stopTest();
    }

    // Guard against BATCH_CHUNK_SIZE being raised back up without re-validating the
    // SOQL budget. See docs/rca/visa-batch-chunk-size-soql-limit-rca.md — a chunk of
    // 20 all-new-enrollee rows measured ~517 SOQL queries against the 200 async
    // ceiling; 5 was empirically verified safe (Database.executeBatch, 15 all-new
    // rows across 3 chunks, 0 errors) with real margin (~142/200 worst case).
    @isTest
    static void shouldUseSafeChunkSize() {
        Assert.isTrue(VisaBatchUploadConstants.BATCH_CHUNK_SIZE <= 5,
            'BATCH_CHUNK_SIZE must not be raised without re-verifying the SOQL budget per new enrollee row '
            + '(see docs/rca/visa-batch-chunk-size-soql-limit-rca.md) — the DML-statement reasoning it was '
            + 'originally sized against does not account for the SOQL cost added by ContactEmailQualityService.');
    }

    // ─── Mock: AsyncApexJobSelector ──────────────────────────────────────────

    private class MockAsyncApexJobSelector implements AsyncApexJobSelector.IAsyncApexJobSelector {
        private Integer inFlightCount;

        MockAsyncApexJobSelector(Integer inFlightCount) { this.inFlightCount = inFlightCount; }

        public Integer countInFlightBatchJobs(String apexClassName) { return inFlightCount; }
        public AsyncApexJob selectBatchJobById(Id jobId) { return null; }
        public AsyncApexJob selectInFlightBatchJob(String apexClassName) { return null; }
    }
}
/**
 * Test coverage for VisaBatchUploadCsvController (TD §20.5 CSV direct upload).
 * Covers chunked row saves riding the line-item trigger's parent auto-creation,
 * preflight duplicate-file / reference-in-use warnings, audit-field stamping on
 * finalize, and the AutoProcessOnUpload__c kill-switch auto-start paths.
 *
 * @group VisaPartnership
 * @see VisaBatchUploadCsvController
 * @see VisaBatchUploadService
 * @see VisaBatchUploadLineItemTriggerHandler
 *
 * History:
 * 2026-07-08: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-09: DigitalAlchemy
 * Duplicate-file hard block coverage: first-chunk rejection on checksum match,
 * later-chunk allowance for the same upload, checksum stamped at first-chunk time.
 *
 * 2026-07-24: DigitalAlchemy
 * Added coverage for the split-and-suffix consolidated-file upload's new surface:
 * the finalizeUpload suppressAlert overload, getJobStatus, and sendCombinedAlerts.
 * MockAsyncApexJobSelector.selectBatchJobById now returns a fabricated Completed job
 * instead of null so getJobStatus has something to read.
 *
 * 2026-07-27: DigitalAlchemy
 * Fixed false-positive duplicate-file block found in BG UAT: saveRows gained an
 * excludeUploadIds param (all existing call sites updated). buildRow gained a
 * batchReference-aware overload; added shouldNotBlock_WhenSiblingGroupUploadIdExcluded
 * (reproduces the exact bug — two sibling groups sharing one checksum) and
 * shouldStillBlock_WhenDuplicateIsNotInExcludeList (proves the fix doesn't weaken
 * genuine duplicate-file detection).
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: removed excludeUploadIds from saveRows (no more sibling
 * groups to exclude — a mixed file now uploads under one reference), suppressAlert from
 * finalizeUpload, and getJobStatus/sendCombinedAlerts entirely (no sequential sibling
 * batches left to poll or consolidate). getPreflight now takes a List<String> voucherTypes
 * and returns PreflightResult.capsByType — updated all call sites and added
 * shouldReturnOneCapEntryPerDetectedType_WhenFileIsMixedType covering the 2-type case.
 * Removed shouldNotBlock_WhenSiblingGroupUploadIdExcluded (tested the removed exclusion)
 * and shouldStillBlock_WhenDuplicateIsNotInExcludeList (redundant with
 * shouldBlockFirstChunk_WhenDuplicateFileChecksumExists once exclusion no longer exists).
 *
 */
@isTest
public class VisaBatchUploadCsvControllerTest {

    static final String TEST_REF      = 'TEST-VISA-CSV-001';
    static final String TEST_CHECKSUM = 'a'.repeat(64);

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUploadCsvController.RowInput buildRow(Integer rowNumber, String email) {
        return buildRow(rowNumber, email, VisaBatchUploadConstants.TYPE_VISA_VIP_A);
    }

    // cardholderType-aware overload — used to build a mixed-type file (both types under
    // the SAME batch reference, per single-record consolidation).
    static VisaBatchUploadCsvController.RowInput buildRow(Integer rowNumber, String email, String cardholderType) {
        VisaBatchUploadCsvController.RowInput row = new VisaBatchUploadCsvController.RowInput();
        row.batchReference      = TEST_REF;
        row.firstName           = 'Test';
        row.lastName            = 'Cardholder ' + rowNumber;
        row.email               = email;
        row.cardholderType      = cardholderType;
        row.eligibleForCompStay = true;
        row.rowNumber           = rowNumber;
        row.withBanyanId        = 'WB-TEST-' + rowNumber;
        return row;
    }

    static void enableAutoProcess(Boolean enabled) {
        insert new VisaBatchUploadSetting__c(
            SetupOwnerId           = UserInfo.getOrganizationId(),
            AutoProcessOnUpload__c = enabled
        );
    }

    // ─── Tests: saveRows ─────────────────────────────────────────────────────

    @isTest
    static void shouldCreateParentAndPendingRows_WhenRowsSaved() {
        List<VisaBatchUploadCsvController.RowInput> rows = new List<VisaBatchUploadCsvController.RowInput>{
            buildRow(1, 'csv.one@example.com'),
            buildRow(2, 'csv.two@example.com')
        };

        Test.startTest();
        VisaBatchUploadCsvController.SaveRowsResult result = VisaBatchUploadCsvController.saveRows(rows, TEST_CHECKSUM, null);
        Test.stopTest();

        Assert.isNotNull(result.uploadId, 'The trigger-created parent Id should be returned');
        Assert.areEqual(2, result.savedCount, 'Both rows should be saved');

        VisaBatchUpload__c parent = [
            SELECT Status__c, VoucherType__c, BatchReference__c, FileChecksum__c FROM VisaBatchUpload__c WHERE Id = :result.uploadId
        ];
        Assert.areEqual(TEST_REF, parent.BatchReference__c, 'Parent should carry the batch reference');
        Assert.areEqual(TEST_CHECKSUM, parent.FileChecksum__c,
            'Checksum should be stamped at first-chunk time so concurrent duplicates are blocked mid-upload');
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PENDING, parent.Status__c, 'Parent should start Pending');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, parent.VoucherType__c,
            'Parent voucher type should derive from the one type present (both rows are VIPA)');

        List<VisaBatchUploadLineItem__c> items = [
            SELECT Status__c, RowNumber__c, IsEligibleForCompStay__c, WithBanyanId__c
            FROM VisaBatchUploadLineItem__c WHERE VisaBatchUpload__c = :result.uploadId ORDER BY RowNumber__c
        ];
        Assert.areEqual(2, items.size(), 'Two line items should exist under the parent');
        Assert.areEqual(VisaBatchUploadConstants.LINE_STATUS_PENDING, items[0].Status__c, 'Rows should be Pending');
        Assert.areEqual(1, items[0].RowNumber__c, 'File row number should be stamped');
        Assert.isTrue(items[0].IsEligibleForCompStay__c, 'Comp-stay flag should be carried over');
        Assert.areEqual('WB-TEST-1', items[0].WithBanyanId__c, 'WithBanyanId should be carried over');
    }

    // Single-record consolidation regression: a chunk mixing both cardholder types under
    // the SAME batch reference must land on ONE parent, stamped VoucherType__c = 'Mixed'.
    @isTest
    static void shouldCreateOneMixedParent_WhenChunkHasBothCardholderTypes() {
        List<VisaBatchUploadCsvController.RowInput> rows = new List<VisaBatchUploadCsvController.RowInput>{
            buildRow(1, 'csv.vipa@example.com', VisaBatchUploadConstants.TYPE_VISA_VIP_A),
            buildRow(2, 'csv.vipb@example.com', VisaBatchUploadConstants.TYPE_VISA_VIP_B)
        };

        Test.startTest();
        VisaBatchUploadCsvController.SaveRowsResult result = VisaBatchUploadCsvController.saveRows(rows, TEST_CHECKSUM, null);
        Test.stopTest();

        Assert.areEqual(2, [SELECT COUNT() FROM VisaBatchUploadLineItem__c WHERE VisaBatchUpload__c = :result.uploadId],
            'Both cardholder types should land under the SAME parent');
        VisaBatchUpload__c parent = [SELECT VoucherType__c FROM VisaBatchUpload__c WHERE Id = :result.uploadId];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_MIXED, parent.VoucherType__c,
            'Parent should be stamped Mixed when both cardholder types are present');
    }

    @isTest
    static void shouldThrow_WhenRowsEmpty() {
        Test.startTest();
        try {
            VisaBatchUploadCsvController.saveRows(new List<VisaBatchUploadCsvController.RowInput>(), TEST_CHECKSUM, null);
            Assert.fail('saveRows should throw for an empty list');
        } catch (AuraHandledException ex) {
            Assert.isNotNull(ex, 'Empty input should surface an AuraHandledException');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrow_WhenChunkTooLarge() {
        List<VisaBatchUploadCsvController.RowInput> rows = new List<VisaBatchUploadCsvController.RowInput>();
        for (Integer i = 0; i <= VisaBatchUploadConstants.CSV_MAX_ROWS_PER_SAVE; i++) {
            rows.add(buildRow(i + 1, 'bulk' + i + '@example.com'));
        }

        Test.startTest();
        try {
            VisaBatchUploadCsvController.saveRows(rows, TEST_CHECKSUM, null);
            Assert.fail('saveRows should reject a chunk above CSV_MAX_ROWS_PER_SAVE');
        } catch (AuraHandledException ex) {
            Assert.isNotNull(ex, 'Oversized chunk should surface an AuraHandledException');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldBlockFirstChunk_WhenDuplicateFileChecksumExists() {
        insert new VisaBatchUpload__c(
            BatchReference__c = 'TEST-VISA-CSV-PRIOR',
            Status__c         = VisaBatchUploadConstants.STATUS_COMPLETE,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now(),
            FileChecksum__c   = TEST_CHECKSUM
        );
        List<VisaBatchUploadCsvController.RowInput> rows = new List<VisaBatchUploadCsvController.RowInput>{
            buildRow(1, 'csv.dup@example.com')
        };

        Test.startTest();
        try {
            VisaBatchUploadCsvController.saveRows(rows, TEST_CHECKSUM, null);
            Assert.fail('The first chunk of a duplicate file must be rejected');
        } catch (AuraHandledException ex) {
            Assert.isNotNull(ex, 'Duplicate file should surface an AuraHandledException');
        }
        Test.stopTest();

        Assert.areEqual(0, [SELECT COUNT() FROM VisaBatchUploadLineItem__c],
            'No line items may be inserted from a duplicate file');
    }

    @isTest
    static void shouldAllowLaterChunks_WhenSameChecksumAndUploadIdPassed() {
        Test.startTest();
        VisaBatchUploadCsvController.SaveRowsResult first = VisaBatchUploadCsvController.saveRows(
            new List<VisaBatchUploadCsvController.RowInput>{ buildRow(1, 'csv.chunk1@example.com') },
            TEST_CHECKSUM, null
        );
        // Second chunk of the SAME upload: checksum now matches the parent stamped by
        // chunk 1 — must not be mistaken for a duplicate file.
        VisaBatchUploadCsvController.SaveRowsResult second = VisaBatchUploadCsvController.saveRows(
            new List<VisaBatchUploadCsvController.RowInput>{ buildRow(2, 'csv.chunk2@example.com') },
            TEST_CHECKSUM, first.uploadId
        );
        Test.stopTest();

        Assert.areEqual(first.uploadId, second.uploadId, 'Both chunks should land on the same parent');
        Assert.areEqual(2, [SELECT COUNT() FROM VisaBatchUploadLineItem__c WHERE VisaBatchUpload__c = :first.uploadId],
            'Both chunks should be saved');
    }

    // ─── Tests: getPreflight ─────────────────────────────────────────────────

    @isTest
    static void shouldReturnCapAndWarnings_WhenDuplicateFileAndReferenceExist() {
        insert new VisaBatchUpload__c(
            BatchReference__c = TEST_REF,
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now(),
            FileChecksum__c   = TEST_CHECKSUM
        );

        Test.startTest();
        VisaBatchUploadCsvController.PreflightResult result = VisaBatchUploadCsvController.getPreflight(
            new List<String>{ VisaBatchUploadConstants.TYPE_VISA_VIP_A }, TEST_CHECKSUM, TEST_REF
        );
        Test.stopTest();

        Assert.areEqual(1, result.capsByType.size(), 'One cap entry should be returned for the one detected type');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, result.capsByType[0].voucherType, 'Cap entry should identify VIPA');
        Assert.areEqual(VisaBatchUploadConstants.VIPA_CAP, result.capsByType[0].cap, 'VIPA cap should be returned');
        Assert.areEqual(0, result.capsByType[0].issuedCount, 'No vouchers exist in test context');
        Assert.areEqual(VisaBatchUploadConstants.VIPA_CAP, result.capsByType[0].remainingSlots, 'Remaining should equal cap');
        Assert.areEqual(1, result.duplicateUploadNames.size(), 'The checksum match should be reported');
        Assert.isTrue(result.referenceInUse, 'The existing reference should be flagged');
        Assert.isFalse(result.autoProcessEnabled, 'Kill switch defaults to off when no setting exists');
    }

    @isTest
    static void shouldReturnNoWarnings_WhenChecksumAndReferenceUnused() {
        Test.startTest();
        VisaBatchUploadCsvController.PreflightResult result = VisaBatchUploadCsvController.getPreflight(
            new List<String>{ VisaBatchUploadConstants.TYPE_VISA_VIP_B }, TEST_CHECKSUM, TEST_REF
        );
        Test.stopTest();

        Assert.areEqual(1, result.capsByType.size(), 'One cap entry should be returned');
        Assert.areEqual(VisaBatchUploadConstants.VIPB_CAP, result.capsByType[0].cap, 'VIPB cap should be returned');
        Assert.areEqual(0, result.duplicateUploadNames.size(), 'No duplicate uploads should be reported');
        Assert.isFalse(result.referenceInUse, 'Unused reference should not be flagged');
    }

    // Single-record consolidation: a mixed-type file's preflight must return one cap
    // entry per detected type, both keyed to the SAME (single) upload record's checks.
    @isTest
    static void shouldReturnOneCapEntryPerDetectedType_WhenFileIsMixedType() {
        Test.startTest();
        VisaBatchUploadCsvController.PreflightResult result = VisaBatchUploadCsvController.getPreflight(
            new List<String>{ VisaBatchUploadConstants.TYPE_VISA_VIP_A, VisaBatchUploadConstants.TYPE_VISA_VIP_B },
            TEST_CHECKSUM, TEST_REF
        );
        Test.stopTest();

        Assert.areEqual(2, result.capsByType.size(), 'A mixed-type file should return two cap entries');
        Set<String> types = new Set<String>();
        for (VisaBatchUploadCsvController.VoucherTypeCapInfo entry : result.capsByType) {
            types.add(entry.voucherType);
        }
        Assert.isTrue(types.contains(VisaBatchUploadConstants.TYPE_VISA_VIP_A), 'VIPA entry should be present');
        Assert.isTrue(types.contains(VisaBatchUploadConstants.TYPE_VISA_VIP_B), 'VIPB entry should be present');
    }

    // ─── Tests: finalizeUpload ───────────────────────────────────────────────

    @isTest
    static void shouldStampAuditAndNotStart_WhenKillSwitchOff() {
        enableAutoProcess(false);
        insert new VisaBatchUpload__c(
            BatchReference__c = TEST_REF,
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
        VisaBatchUpload__c upload = [SELECT Id FROM VisaBatchUpload__c LIMIT 1];

        Test.startTest();
        VisaBatchUploadCsvController.FinalizeResult result = VisaBatchUploadCsvController.finalizeUpload(
            upload.Id, 'vipa-batch.csv', 2, TEST_CHECKSUM
        );
        Test.stopTest();

        Assert.isFalse(result.autoStarted, 'Batch must not start while the kill switch is off');
        Assert.isNotNull(result.message, 'A manual-start message should be returned');

        VisaBatchUpload__c stamped = [
            SELECT FileName__c, FileRowCount__c, FileChecksum__c, Status__c FROM VisaBatchUpload__c WHERE Id = :upload.Id
        ];
        Assert.areEqual('vipa-batch.csv', stamped.FileName__c, 'File name should be stamped');
        Assert.areEqual(2, stamped.FileRowCount__c, 'File row count should be stamped');
        Assert.areEqual(TEST_CHECKSUM, stamped.FileChecksum__c, 'File checksum should be stamped');
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PENDING, stamped.Status__c, 'Status should remain Pending');
    }

    @isTest
    static void shouldAutoStartBatch_WhenKillSwitchOn() {
        enableAutoProcess(true);
        insert new VisaBatchUpload__c(
            BatchReference__c = TEST_REF,
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
        VisaBatchUpload__c upload = [SELECT Id FROM VisaBatchUpload__c LIMIT 1];

        Test.startTest();
        VisaBatchUploadCsvController.FinalizeResult result = VisaBatchUploadCsvController.finalizeUpload(
            upload.Id, 'vipa-batch.csv', 0, TEST_CHECKSUM
        );

        Assert.isTrue(result.autoStarted, 'Batch should auto-start while the kill switch is on');
        Assert.isNotNull(result.jobId, 'The batch job Id should be returned');

        // Assert mid-flight state before stopTest forces the (empty) batch to finish
        VisaBatchUpload__c mid = [SELECT Status__c, BatchJobId__c FROM VisaBatchUpload__c WHERE Id = :upload.Id];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PROCESSING, mid.Status__c, 'Status should flip to Processing');
        Assert.areEqual(result.jobId, mid.BatchJobId__c, 'BatchJobId__c should be stamped');
        Test.stopTest();
    }

    @isTest
    static void shouldReturnGuardMessage_WhenAutoStartBlockedByInFlightRun() {
        enableAutoProcess(true);
        insert new VisaBatchUpload__c(
            BatchReference__c = TEST_REF,
            Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
            VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            UploadedDate__c   = DateTime.now()
        );
        VisaBatchUpload__c upload = [SELECT Id FROM VisaBatchUpload__c LIMIT 1];
        AsyncApexJobSelector.setInstance(new MockAsyncApexJobSelector(1));

        Test.startTest();
        VisaBatchUploadCsvController.FinalizeResult result = VisaBatchUploadCsvController.finalizeUpload(
            upload.Id, 'vipa-batch.csv', 0, TEST_CHECKSUM
        );
        Test.stopTest();

        Assert.isFalse(result.autoStarted, 'Guard rejection must not report auto-start');
        Assert.areEqual(VisaBatchUploadConstants.ERROR_BATCH_ALREADY_RUNNING, result.message,
            'The guard message should be returned, not thrown — rows stay saved');

        VisaBatchUpload__c stamped = [SELECT Status__c, FileName__c FROM VisaBatchUpload__c WHERE Id = :upload.Id];
        Assert.areEqual(VisaBatchUploadConstants.STATUS_PENDING, stamped.Status__c, 'Status should remain Pending');
        Assert.areEqual('vipa-batch.csv', stamped.FileName__c, 'Audit trail should still be stamped');
    }

    @isTest
    static void shouldThrow_WhenFinalizeUploadIdNull() {
        Test.startTest();
        try {
            VisaBatchUploadCsvController.finalizeUpload(null, 'x.csv', 0, TEST_CHECKSUM);
            Assert.fail('finalizeUpload should throw when uploadId is null');
        } catch (AuraHandledException ex) {
            Assert.isNotNull(ex, 'Null uploadId should surface an AuraHandledException');
        }
        Test.stopTest();
    }

    // ─── Mock: AsyncApexJobSelector ──────────────────────────────────────────

    private class MockAsyncApexJobSelector implements AsyncApexJobSelector.IAsyncApexJobSelector {
        private Integer inFlightCount;

        MockAsyncApexJobSelector(Integer inFlightCount) { this.inFlightCount = inFlightCount; }

        public Integer countInFlightBatchJobs(String apexClassName) { return inFlightCount; }
        public AsyncApexJob selectInFlightBatchJob(String apexClassName) { return null; }

        public AsyncApexJob selectBatchJobById(Id jobId) {
            return (AsyncApexJob) JSON.deserialize(
                '{"attributes":{"type":"AsyncApexJob"},"Status":"Completed"}', AsyncApexJob.class);
        }
    }
}
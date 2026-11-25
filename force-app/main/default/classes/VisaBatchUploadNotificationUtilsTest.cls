/**
 * Test coverage for VisaBatchUploadNotificationUtils.
 * Covers the cap monitoring alert branches (no-op above threshold, approaching-cap,
 * cap-exceeded) and the existing-member alert (no-op on empty, sent with items).
 *
 * Email sends are asserted via Limits.getEmailInvocations() — test context never
 * delivers real email, but invocations are still counted.
 *
 * @group VisaPartnership
 * @see VisaBatchUploadNotificationUtils
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-07-03: DigitalAlchemy
 * Initial version — added alongside the monitoring-only cap alert rework.
 *
 * 2026-07-10: DigitalAlchemy
 * Added batch failure-alert tests (sent on chunk errors, no-op on clean job) with a
 * mocked AsyncApexJobSelector — AsyncApexJob rows cannot be inserted in tests.
 *
 * 2026-07-24: DigitalAlchemy
 * Added coverage for the List<CapAlertEntry>/List<ExistingMemberEntry> overloads used
 * by the split-and-suffix consolidated-file upload's combined alert.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: CapAlertEntry gained an explicit voucherType constructor
 * arg (decoupled from entry.upload.VoucherType__c, which can now be 'Mixed') — updated
 * all three testCombinedCapAlert_* constructor calls. Removed the
 * testCombinedExistingMemberAlert_* tests and the ExistingMemberEntry class/list overload
 * they covered — dead once sendCombinedAlerts (their only caller) was removed; the
 * single-upload sendExistingMemberAlert(upload, items) already lists each item's own
 * CardholderType__c per line and needed no change for Mixed uploads.
 *
 */
@isTest
public class VisaBatchUploadNotificationUtilsTest {

    // ─── Setup ───────────────────────────────────────────────────────────────

    @TestSetup
    static void setup() {
        insert new List<VisaBatchUpload__c>{
            new VisaBatchUpload__c(
                BatchReference__c = 'TEST-VISA-NOTIF-001',
                Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
                VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_A,
                UploadedDate__c   = DateTime.now()
            ),
            new VisaBatchUpload__c(
                BatchReference__c = 'TEST-VISA-NOTIF-001-VI',
                Status__c         = VisaBatchUploadConstants.STATUS_PENDING,
                VoucherType__c    = VisaBatchUploadConstants.TYPE_VISA_VIP_B,
                UploadedDate__c   = DateTime.now()
            )
        };
    }

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUpload__c getUpload() {
        return [SELECT Id, Name, VoucherType__c FROM VisaBatchUpload__c WHERE VoucherType__c = :VisaBatchUploadConstants.TYPE_VISA_VIP_A LIMIT 1];
    }

    static VisaBatchUpload__c getSecondUpload() {
        return [SELECT Id, Name, VoucherType__c FROM VisaBatchUpload__c WHERE VoucherType__c = :VisaBatchUploadConstants.TYPE_VISA_VIP_B LIMIT 1];
    }

    // ─── Tests: Cap Alert ────────────────────────────────────────────────────

    @isTest
    static void testCapAlert_NoOp_WhenWellBelowThreshold() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        // 100 of 500 issued → remaining 400 > threshold 50 → no email
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(upload, 100, 500);
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, invocations, 'No alert should be sent while remaining slots exceed the threshold');
    }

    @isTest
    static void testCapAlert_Sent_WhenApproachingCap() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        // 460 of 500 issued → remaining 40 <= threshold 50 → alert
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(upload, 460, 500);
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Approaching-cap alert should be sent when remaining <= threshold');
    }

    @isTest
    static void testCapAlert_Sent_WhenCapExceeded() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        // 510 of 500 issued → remaining -10 → EXCEEDED alert (monitoring-only; never blocked)
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(upload, 510, 500);
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Exceeded-cap alert should be sent when issuance passes the cap');
    }

    // ─── Tests: Existing Member Alert ────────────────────────────────────────

    @isTest
    static void testExistingMemberAlert_NoOp_WhenNoItems() {
        VisaBatchUpload__c upload = getUpload();

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendExistingMemberAlert(upload, new List<VisaBatchUploadLineItem__c>());
        VisaBatchUploadNotificationUtils.sendExistingMemberAlert(upload, null);
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, invocations, 'No existing-member alert should be sent for an empty or null list');
    }

    @isTest
    static void testExistingMemberAlert_Sent_WithItems() {
        VisaBatchUpload__c upload = getUpload();
        List<VisaBatchUploadLineItem__c> items = new List<VisaBatchUploadLineItem__c>{
            new VisaBatchUploadLineItem__c(
                Email__c          = 'existing.member@test.com',
                CardholderType__c = VisaBatchUploadConstants.TYPE_VISA_VIP_A
            )
        };

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendExistingMemberAlert(upload, items);
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Existing-member alert should be sent when items are present');
    }

    // ─── Tests: Batch Failure Alert (2026-07-10) ─────────────────────────────

    @isTest
    static void testBatchFailureAlert_Sent_WhenJobHasErrors() {
        AsyncApexJobSelector.setInstance(new MockAsyncApexJobSelector(2));

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendBatchFailureAlert(
            SObjectUtil.getMockUpSObjectId('AsyncApexJob', '1'), 'VoucherExpirationBatch');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Failure alert should be sent when the job has chunk errors');
    }

    @isTest
    static void testBatchFailureAlert_NoOp_WhenJobClean() {
        AsyncApexJobSelector.setInstance(new MockAsyncApexJobSelector(0));

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendBatchFailureAlert(
            SObjectUtil.getMockUpSObjectId('AsyncApexJob', '1'), 'VisaTagRemovalBatch');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, invocations, 'No alert should be sent for a clean job');
    }

    // ─── Tests: Consolidated Cap Alert (2026-07-24) ──────────────────────────

    @isTest
    static void testCombinedCapAlert_NoOp_WhenNoEntryTripsThreshold() {
        List<VisaBatchUploadNotificationUtils.CapAlertEntry> entries = new List<VisaBatchUploadNotificationUtils.CapAlertEntry>{
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_A, 100, 500),
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getSecondUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_B, 200, 1000)
        };

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(entries, 'TEST-VISA-NOTIF-001');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, invocations, 'No combined alert should be sent when neither type trips the threshold');
    }

    @isTest
    static void testCombinedCapAlert_OneEmail_WhenOnlyOneEntryTrips() {
        List<VisaBatchUploadNotificationUtils.CapAlertEntry> entries = new List<VisaBatchUploadNotificationUtils.CapAlertEntry>{
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_A, 100, 500),
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getSecondUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_B, 960, 1000)
        };

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(entries, 'TEST-VISA-NOTIF-001');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Exactly one combined email should be sent when only one type trips the threshold');
    }

    @isTest
    static void testCombinedCapAlert_OneEmail_WhenBothEntriesTrip() {
        List<VisaBatchUploadNotificationUtils.CapAlertEntry> entries = new List<VisaBatchUploadNotificationUtils.CapAlertEntry>{
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_A, 460, 500),
            new VisaBatchUploadNotificationUtils.CapAlertEntry(getSecondUpload(), VisaBatchUploadConstants.TYPE_VISA_VIP_B, 1010, 1000)
        };

        Test.startTest();
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(entries, 'TEST-VISA-NOTIF-001');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(1, invocations, 'Still exactly one email — both types are consolidated into one send, not two');
    }

    @isTest
    static void testCombinedCapAlert_NoOp_WhenEntriesEmpty() {
        Test.startTest();
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(new List<VisaBatchUploadNotificationUtils.CapAlertEntry>(), 'TEST-VISA-NOTIF-001');
        VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded((List<VisaBatchUploadNotificationUtils.CapAlertEntry>) null, 'TEST-VISA-NOTIF-001');
        Integer invocations = Limits.getEmailInvocations();
        Test.stopTest();

        Assert.areEqual(0, invocations, 'No email for an empty or null entries list');
    }

    // ─── Mock: AsyncApexJobSelector ──────────────────────────────────────────

    // AsyncApexJob rows cannot be inserted in tests; the read-only outcome fields
    // are fabricated via JSON deserialization.
    private class MockAsyncApexJobSelector implements AsyncApexJobSelector.IAsyncApexJobSelector {
        private Integer numberOfErrors;

        MockAsyncApexJobSelector(Integer numberOfErrors) { this.numberOfErrors = numberOfErrors; }

        public Integer countInFlightBatchJobs(String apexClassName) { return 0; }
        public AsyncApexJob selectInFlightBatchJob(String apexClassName) { return null; }
        public AsyncApexJob selectBatchJobById(Id jobId) {
            return (AsyncApexJob) JSON.deserialize(
                '{"attributes":{"type":"AsyncApexJob"},' +
                '"Status":"Completed",' +
                '"NumberOfErrors":' + numberOfErrors + ',' +
                '"TotalJobItems":5,' +
                '"JobItemsProcessed":5,' +
                '"ExtendedStatus":"First error: test failure"}',
                AsyncApexJob.class
            );
        }
    }
}
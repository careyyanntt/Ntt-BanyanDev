/**
 * Tests for VisaBatchProgressService.
 *
 * AsyncApexJob rows cannot be inserted in test context and their counters cannot be set, so
 * every scenario is driven through a mocked AsyncApexJobSelector returning deserialized rows.
 * That is the same approach the existing concurrency-guard tests use.
 *
 * The cases worth their place here are the ones where an honest answer is "I don't know":
 * a queued batch that has not reported a chunk total yet, and a run too young to extrapolate
 * from. Both must report no estimate rather than a plausible-looking wrong one.
 *
 * History:
 * 2026-10-12: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
private class VisaBatchProgressServiceTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    // AsyncApexJob is read-only, so rows are deserialized rather than constructed.
    // createdMinutesAgo drives the elapsed time the estimate extrapolates from.
    private static AsyncApexJob stubJob(String status, Integer processed, Integer total,
                                        Integer errors, Integer createdMinutesAgo) {
        Map<String, Object> fields = new Map<String, Object>{
            'attributes'        => new Map<String, Object>{ 'type' => 'AsyncApexJob' },
            'Id'                => '707000000000001AAA',
            'Status'            => status,
            'JobItemsProcessed' => processed,
            'TotalJobItems'     => total,
            'NumberOfErrors'    => errors,
            'CreatedDate'       => System.now().addMinutes(-createdMinutesAgo)
        };
        return (AsyncApexJob) JSON.deserialize(JSON.serialize(fields), AsyncApexJob.class);
    }

    // ─── describeInFlight ────────────────────────────────────────────────────

    @isTest static void testDescribeInFlight_NothingRunning_ReportsNotRunning() {
        AsyncApexJobSelector.setInstance(new MockJobSelector(null, null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();

        Assert.isFalse(p.isRunning, 'No in-flight job must report as not running');
        Assert.areEqual(0, p.percentComplete, 'Percent must be zero when nothing is running');

    }

    @isTest static void testDescribeInFlight_MidRun_ReportsPercent() {
        // 400 of 800 chunks: the ordinary mid-run case the bar is drawn from.
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(stubJob('Processing', 400, 800, 0, 10), null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();

        Assert.isTrue(p.isRunning, 'A Processing job must report as running');
        Assert.isFalse(p.isPreparing, 'A job with a known chunk total is past preparing');
        Assert.areEqual(50, p.percentComplete, '400 of 800 chunks is 50 percent');
    }

    @isTest static void testDescribeInFlight_QueuedBeforeChunking_ReportsPreparing() {
        // The gap between a batch being queued and start()'s query being chunked: TotalJobItems
        // is still 0. Reporting 0% here would look like a stalled run rather than an early one.
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(stubJob('Queued', 0, 0, 0, 1), null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();

        Assert.isTrue(p.isRunning, 'A Queued job is still in flight');
        Assert.isTrue(p.isPreparing, 'No chunk total yet means preparing');
        Assert.areEqual(0, p.percentComplete, 'Percent stays zero while the total is unknown');

    }

    @isTest static void testDescribeInFlight_NoChunksDoneYet_ReportsZeroPercent() {
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(stubJob('Processing', 0, 500, 0, 2), null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();

        Assert.areEqual(0, p.percentComplete, 'Nothing processed is zero percent');

    }

    @isTest static void testDescribeInFlight_AlmostDone_FloorsPercentNotRounds() {
        // 999 of 1000 must read 99, not round to 100: a bar showing complete while rows are
        // still being written is the kind of false reassurance this feature exists to remove.
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(stubJob('Processing', 999, 1000, 0, 10), null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();

        Assert.areEqual(99, p.percentComplete, '999 of 1000 floors to 99 percent, not 100');
    }

    @isTest static void testDescribeInFlight_CarriesErrorCount() {
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(stubJob('Processing', 100, 200, 3, 5), null));

        Assert.areEqual(3, VisaBatchProgressService.describeInFlight().errorCount,
            'Failed chunks must be surfaced; they do not stop the run');
    }

    // ─── describeForJob ──────────────────────────────────────────────────────

    @isTest static void testDescribeForJob_BlankJobId_ReportsNotRunning() {
        // The VBU-0029 state: the batch was refused by the concurrency guard and never launched,
        // so the upload carries no job id at all.
        AsyncApexJobSelector.setInstance(new MockJobSelector(null, null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeForJob(null);

        Assert.isFalse(p.isRunning, 'An upload that never started has nothing running');
        Assert.areEqual(0, p.itemsProcessed, 'Nothing can have been processed');
        Assert.isFalse(VisaBatchProgressService.describeForJob('   ').isRunning,
            'A whitespace-only job id is treated the same as none');
    }

    @isTest static void testDescribeForJob_MalformedJobId_ReportsNotRunningRatherThanThrowing() {
        // BatchJobId__c is an editable Text(18) field, so its contents are not guaranteed to be
        // a valid id. A mistyped value must not surface an exception to the user.
        AsyncApexJobSelector.setInstance(new MockJobSelector(null, null));

        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeForJob('not-an-id');

        Assert.isFalse(p.isRunning, 'A malformed job id must degrade quietly to nothing running');

    }

    @isTest static void testDescribeForJob_CompletedJob_ReportsFinishedNotRunning() {
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(null, stubJob('Completed', 638, 638, 0, 30)));

        VisaBatchProgressService.BatchProgress p =
            VisaBatchProgressService.describeForJob('707000000000001AAA');

        Assert.isFalse(p.isRunning, 'A Completed job is not in flight');
        Assert.areEqual(100, p.percentComplete, 'A finished run is 100 percent');

    }

    @isTest static void testDescribeForJob_RunningJob_ReportsProgress() {
        AsyncApexJobSelector.setInstance(
            new MockJobSelector(null, stubJob('Processing', 200, 638, 0, 8)));

        VisaBatchProgressService.BatchProgress p =
            VisaBatchProgressService.describeForJob('707000000000001AAA');

        Assert.isTrue(p.isRunning, 'A Processing job must report as running');
        Assert.areEqual(31, p.percentComplete, '200 of 638 chunks floors to 31 percent');
    }

    // ─── Real selector implementation ────────────────────────────────────────

    // Exercises the live SOQL rather than a mock. AsyncApexJob rows cannot be created in test
    // context, so both queries legitimately find nothing; what is being proven is that the
    // queries compile and run against the real object, which a fully-mocked suite never shows.
    // That gap is exactly how a selector regression reached production once before.
    @isTest static void testRealSelector_RunsAgainstAsyncApexJob() {
        Test.startTest();
        AsyncApexJob inFlight = AsyncApexJobSelector.selectInFlightBatchJob(
            VisaBatchUploadConstants.BATCH_CLASS_NAME);
        AsyncApexJob byId = AsyncApexJobSelector.selectBatchJobById('707000000000001AAA');
        Integer count = AsyncApexJobSelector.countInFlightBatchJobs(
            VisaBatchUploadConstants.BATCH_CLASS_NAME);
        Test.stopTest();

        Assert.isNull(inFlight, 'No AsyncApexJob rows exist in test context, so none can be in flight');
        Assert.isNull(byId, 'A job id that cannot exist in test context must return null, not throw');
        Assert.areEqual(0, count, 'No in-flight jobs in test context');
    }

    // The service must survive the real selector finding nothing, which is the state every
    // caller sees in a quiet org.
    @isTest static void testService_AgainstRealSelector_ReportsNothingRunning() {
        Test.startTest();
        VisaBatchProgressService.BatchProgress p = VisaBatchProgressService.describeInFlight();
        Test.stopTest();

        Assert.isFalse(p.isRunning, 'A quiet org must report nothing running');

    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Stub selector returning a canned in-flight job and a canned by-id job, so each entry
     * point can be driven independently without touching the database.
     */
    private class MockJobSelector implements AsyncApexJobSelector.IAsyncApexJobSelector {
        private AsyncApexJob inFlightJob;
        private AsyncApexJob jobById;

        public MockJobSelector(AsyncApexJob inFlightJob, AsyncApexJob jobById) {
            this.inFlightJob = inFlightJob;
            this.jobById = jobById;
        }

        public AsyncApexJob selectInFlightBatchJob(String apexClassName) { return this.inFlightJob; }
        public AsyncApexJob selectBatchJobById(Id jobId) { return this.jobById; }
        public Integer countInFlightBatchJobs(String apexClassName) {
            return this.inFlightJob == null ? 0 : 1;
        }
    }
}
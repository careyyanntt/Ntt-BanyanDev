/**
 * Scheduled batch that expires lapsed Visa partner state on LoyaltyProgramMember.
 * Two independent cleanups ride the same nightly run:
 * 1. Tag removal: the Visa tag values on Tag__c are removed once TagExpiryDate__c
 *    passes. Per the BG tier-calculation spec (2026-07-14) that date is member
 *    activation + 1 year (tagging + 1 year fallback for members who never
 *    activate). Non-Visa tag values a member carries are preserved.
 * 2. Fast-track cleanup: FastTrackEligible__c / FastTrackExpiryDate__c are cleared
 *    when the VIPB fast-track window lapsed without a tier upgrade — previously a
 *    documented known limitation (consumers already ignore lapsed flags; this makes
 *    the data match the behaviour). NOTE: the window floor is 31 Aug 2027 for the
 *    whole programme, so every unconsumed fast track clears on the 1 Sep 2027 run.
 *
 * Confirmed per BG (2026-07-14): removal is STRIP-ONLY — the member's tier is never
 * recalculated here. A status-matched tier survives until its own TierExpirationDate
 * and is then re-evaluated organically by the annual new-year run.
 *
 * This service can be called by:
 * - LoyaltyDailyMaintenanceScheduler (the single nightly cron entry)
 * - Anonymous Apex (Database.executeBatch(new VisaTagRemovalBatch()))
 *
 * Key Features:
 * - Query via LoyaltyMembershipSelector.selectMembersWithExpiredVisaBenefits
 * - Removes only the Visa tag values (Tag__c is a multi-select; other values kept)
 * - Partial-success DML via DatabaseUtils so one bad row cannot block the sweep
 * - Kill switch: BatchJobSetting__c.DisableVisaTagRemoval__c — read at enqueue
 *   time; when on, every chunk no-ops (manual runs respect it too)
 * - finish() emails the BG recipients when any chunk finished with errors
 * - Tag removal does not touch benefits or vouchers already granted — expiry of
 *   those is governed by their own ExpirationDate / tier expiration
 *
 * @group VisaPartnership
 * @see LoyaltyMembershipSelector
 * @see VisaBatchUploadConstants
 * @see LoyaltyDailyMaintenanceScheduler
 * @see VoucherExpirationBatch
 *
 * History:
 * 2026-07-10: DigitalAlchemy
 * Initial version (BG demo feedback: Tag values removed after 1 year from tagging;
 * fast-track stale-flag cleanup folded in per review).
 *
 * 2026-07-10: DigitalAlchemy
 * Scheduling consolidated into LoyaltyDailyMaintenanceScheduler: dropped the Schedulable
 * interface (single scheduling surface). Added the BatchJobSetting__c kill switch and
 * the finish() failure alert email.
 *
 * 2026-07-15: DigitalAlchemy
 * Documentation only — expiry rule confirmed by the BG tier-calculation spec
 * (2026-07-14): TagExpiryDate__c is activation-anchored (stamped by the LPM trigger
 * handler at activation, tagging + 1 year fallback) and removal stays strip-only
 * (no tier recalculation; the tier lives until its own TierExpirationDate).
 * No behavioural change to this batch.
 *
 */
public without sharing class VisaTagRemovalBatch implements Database.Batchable<SObject> {

    // ─── Public API ──────────────────────────────────────────────────────────

    // Kill switch snapshot — read once when the job is enqueued (constructor runs in
    // the scheduler's transaction) and serialized into every execute() chunk.
    private Boolean isDisabled;

    public VisaTagRemovalBatch() {
        BatchJobSetting__c setting = BatchJobSetting__c.getInstance();
        this.isDisabled = setting != null && setting.DisableVisaTagRemoval__c == true;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return LoyaltyMembershipSelector.selectMembersWithExpiredVisaBenefits();
    }

    public void execute(Database.BatchableContext bc, List<LoyaltyProgramMember> scope) {
        if (this.isDisabled) {
            System.debug(LoggingLevel.WARN, 'VisaTagRemovalBatch: kill switch on (BatchJobSetting__c.DisableVisaTagRemoval__c) — chunk skipped.');
            return;
        }
        List<LoyaltyProgramMember> membersToUpdate = new List<LoyaltyProgramMember>();

        for (LoyaltyProgramMember member : scope) {
            Boolean changed = false;
            LoyaltyProgramMember memberUpdate = new LoyaltyProgramMember(Id = member.Id);

            // 1. Expired Visa tag → strip the Visa values, keep any other tags
            if (member.TagExpiryDate__c != null && member.TagExpiryDate__c <= Date.today()
                && String.isNotBlank(member.Tag__c)) {
                memberUpdate.Tag__c           = removeVisaTagValues(member.Tag__c);
                memberUpdate.TagExpiryDate__c = null;
                changed = true;
            }

            // 2. Lapsed, unconsumed fast track → clear the stale flags
            if (member.FastTrackEligible__c == true && member.FastTrackExpiryDate__c != null
                && member.FastTrackExpiryDate__c < Date.today()) {
                memberUpdate.FastTrackEligible__c   = false;
                memberUpdate.FastTrackExpiryDate__c = null;
                changed = true;
            }

            if (changed) {
                membersToUpdate.add(memberUpdate);
            }
        }

        if (!membersToUpdate.isEmpty()) {
            DatabaseUtils.updateSObjects(membersToUpdate, false);
        }
    }

    public void finish(Database.BatchableContext bc) {
        // Alerts BG when any chunk failed — partial-success row errors are handled in
        // execute(); this catches whole-chunk failures (unhandled exceptions).
        VisaBatchUploadNotificationUtils.sendBatchFailureAlert(bc.getJobId(), 'VisaTagRemovalBatch');
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    /**
     * Removes the two Visa tag values from a multi-select value string, preserving
     * any other tag values. Returns null when nothing remains (clears the field).
     */
    @TestVisible
    private static String removeVisaTagValues(String tags) {
        List<String> remaining = new List<String>();
        for (String tag : tags.split(';')) {
            String trimmed = tag.trim();
            if (trimmed != VisaBatchUploadConstants.TAG_VIPA
                && trimmed != VisaBatchUploadConstants.TAG_VIPB
                && trimmed != '') {
                remaining.add(trimmed);
            }
        }
        return remaining.isEmpty() ? null : String.join(remaining, ';');
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaTagRemovalBatchException extends Exception {}
}
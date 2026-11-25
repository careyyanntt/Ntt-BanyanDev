/**
 * Apex controller for the visaBatchUploadAction LWC quick action.
 * Provides methods to retrieve upload summary info and to trigger
 * the VisaCardholderBatch on demand from the record page.
 *
 * This service can be called by:
 * - visaBatchUploadAction (LWC quick action)
 *
 * Key Features:
 * - Guards against double-triggering via Status__c check with FOR UPDATE lock
 * - Cross-upload guard: refuses to start while another VisaCardholderBatch is in flight
 * - Stamps ProcessedBy__c with the current user on batch trigger
 * - Returns upload summary DTO for the LWC confirmation dialog
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see AsyncApexJobSelector
 * @see visaBatchUploadAction
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-03: DigitalAlchemy
 * Added cross-upload concurrency guard via AsyncApexJobSelector — only one
 * VisaCardholderBatch run may be in flight org-wide, preventing duplicate
 * enrollment/vouchers when two uploads with overlapping cardholders run together.
 *
 * 2026-07-08: DigitalAlchemy
 * triggerBatch guard-and-launch logic extracted to VisaBatchUploadService.startBatch
 * (TD §20.2) so the CSV direct-upload auto-start shares identical guards; this
 * controller now delegates and wraps service errors as AuraHandledException.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: an upload's VoucherType__c can now be 'Mixed', which no
 * longer identifies a single cap to show. getUploadSummary replaces the flat
 * issuedCount/cap/remainingSlots fields with UploadSummary.capBreakdown — one entry per
 * distinct CardholderType__c actually present among the upload's own line items
 * (VisaBatchUploadLineItemSelector.selectDistinctCardholderTypesByUploadId), so the
 * record page's Program Capacity Status still shows every relevant cap, just as more
 * than one tile when the record is Mixed.
 *
 * 2026-08-20: DigitalAlchemy
 * Fixed Program Capacity Status showing the wrong cap/issuedCount for every existing
 * upload: selectDistinctCardholderTypesByUploadId returns the raw CardholderType__c off
 * line items, and every historical row still carries the pre-2026-08-03 long-form value
 * ('VISA VIP A'/'VISA VIP B') — the cap ternary compared against the short code only, so
 * legacy rows always fell into the VIPB branch. Now uses VisaBatchUploadConstants.isVipA(),
 * which recognizes both forms.
 *
 */
public with sharing class VisaBatchUploadController {

    // ─── Public API ──────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static UploadSummary getUploadSummary(Id uploadId) {
        VisaBatchUpload__c upload = VisaBatchUploadSelector.selectById(uploadId);

        Integer pendingCount = VisaBatchUploadLineItemSelector.countPendingByUploadId(uploadId);

        UploadSummary summary = new UploadSummary();
        summary.uploadId      = upload.Id;
        summary.uploadName    = upload.Name;
        summary.status        = upload.Status__c;
        summary.voucherType   = upload.VoucherType__c;
        summary.totalRows     = (Integer)(upload.TotalRows__c != null ? upload.TotalRows__c : 0);
        summary.pendingRows   = pendingCount;

        // One cap tile per type actually present on this upload's line items — reading
        // upload.VoucherType__c alone would miss a second type on a 'Mixed' record.
        for (String voucherType : VisaBatchUploadLineItemSelector.selectDistinctCardholderTypesByUploadId(uploadId)) {
            Integer issuedCount = VisaCardholderBatch.queryIssuedCountStatic(voucherType);
            Integer cap         = VisaBatchUploadConstants.isVipA(voucherType)
                ? VisaBatchUploadConstants.VIPA_CAP
                : VisaBatchUploadConstants.VIPB_CAP;

            VoucherTypeSummary capInfo = new VoucherTypeSummary();
            capInfo.voucherType    = voucherType;
            capInfo.issuedCount    = issuedCount;
            capInfo.cap            = cap;
            capInfo.remainingSlots = cap - issuedCount;
            summary.capBreakdown.add(capInfo);
        }
        return summary;
    }

    // Delegates guard-and-launch to VisaBatchUploadService so this quick-action path
    // and the CSV direct-upload auto-start run identical guards (TD §20.2).
    @AuraEnabled
    public static String triggerBatch(Id uploadId) {
        try {
            return VisaBatchUploadService.startBatch(uploadId);
        } catch (VisaBatchUploadService.VisaBatchUploadServiceException e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // Progress for one upload's own batch, read from the job id stamped on the record.
    // Not cacheable: the whole point is that the value changes while the caller watches it.
    @AuraEnabled
    public static VisaBatchProgressService.BatchProgress getBatchProgress(Id uploadId) {
        try {
            VisaBatchUpload__c upload = VisaBatchUploadSelector.selectById(uploadId);
            return VisaBatchProgressService.describeForJob(upload == null ? null : upload.BatchJobId__c);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // Whether any VISA batch is running org-wide, and how far along. Called before an upload
    // starts so the screen can hold the user back rather than let them parse a file and be
    // refused by the concurrency guard at the very end (TD §20.2).
    @AuraEnabled
    public static VisaBatchProgressService.BatchProgress getInFlightBatchProgress() {
        try {
            return VisaBatchProgressService.describeInFlight();
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Summary DTO returned to the LWC confirmation dialog.
     */
    public class UploadSummary {
        /** Salesforce record Id of the VisaBatchUpload__c */
        @AuraEnabled public Id      uploadId;
        /** Auto-number name e.g. VBU-0001 */
        @AuraEnabled public String  uploadName;
        /** Pending / Processing / Complete / Complete with Errors */
        @AuraEnabled public String  status;
        /** VISA VIP A, VISA VIP B, or Mixed when the upload's line items span both */
        @AuraEnabled public String  voucherType;
        /** Total line item rows in this upload */
        @AuraEnabled public Integer totalRows;
        /** Rows still in Pending or Failed state */
        @AuraEnabled public Integer pendingRows;
        /** One cap tile per cardholder type actually present in this upload's line items */
        @AuraEnabled public List<VoucherTypeSummary> capBreakdown;

        public UploadSummary() {
            this.capBreakdown = new List<VoucherTypeSummary>();
        }
    }

    /**
     * One cardholder type's programme cap position, part of UploadSummary.capBreakdown.
     */
    public class VoucherTypeSummary {
        /** 'VISA VIP A' or 'VISA VIP B' */
        @AuraEnabled public String  voucherType;
        /** Vouchers already issued across all uploads for this type */
        @AuraEnabled public Integer issuedCount;
        /** Programme cap (500 for VIPA, 1000 for VIPB) */
        @AuraEnabled public Integer cap;
        /** Remaining slots before cap is hit */
        @AuraEnabled public Integer remainingSlots;
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadControllerException extends Exception {}
}
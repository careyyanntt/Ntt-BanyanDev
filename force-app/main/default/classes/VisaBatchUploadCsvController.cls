/**
 * Apex controller for the visaBatchUploadCsv LWC — the CSV direct-upload screen (TD §20.5).
 * Receives rows already parsed in the browser (the CSV file itself is never stored),
 * inserts them as VisaBatchUploadLineItem__c in chunks, stamps the file audit trail
 * on the parent, and auto-starts VisaCardholderBatch when the kill switch allows.
 *
 * This service can be called by:
 * - visaBatchUploadCsv (LWC tab)
 *
 * Key Features:
 * - Chunked row inserts ride the existing VisaBatchUploadLineItemTrigger parent
 *   auto-creation — the intake pipeline is identical to Data Loader (TD §4 Step 2)
 * - Preflight: cap position, duplicate-file (checksum) and reference-in-use warnings
 * - Audit stamping: FileName__c, FileRowCount__c, FileChecksum__c (no file storage)
 * - Auto-start via VisaBatchUploadService.startBatch — identical guards to the
 *   Process Batch quick action; gated by VisaBatchUploadSetting__c.AutoProcessOnUpload__c
 *
 * @group VisaPartnership
 * @see VisaBatchUploadService
 * @see VisaBatchUploadLineItemTriggerHandler
 * @see visaBatchUploadCsv
 *
 * History:
 * 2026-07-08: DigitalAlchemy
 * Initial version — TD §20.5 Option C (owned upload UI, parse-and-discard).
 *
 * 2026-07-09: DigitalAlchemy
 * Duplicate-file handling upgraded from warning to HARD BLOCK per BG (clean data):
 * saveRows now takes fileChecksum + uploadId, rejects the first chunk when the
 * checksum matches any existing upload, and stamps the checksum on the parent at
 * first-chunk time (was finalize) to close the concurrent-upload window.
 *
 * 2026-07-24: DigitalAlchemy
 * Split-and-suffix consolidated-file upload (BG feedback): finalizeUpload now takes
 * an optional suppressAlert flag threaded through to VisaBatchUploadService.startBatch,
 * and two new methods support the LWC's two-stage sequencing — getJobStatus (poll job 1
 * to completion before launching job 2, since only one VisaCardholderBatch may run
 * org-wide) and sendCombinedAlerts (one email per alert kind covering both types, sent
 * once both jobs finish, instead of one email per batch).
 *
 * 2026-07-27: DigitalAlchemy
 * Fixed false-positive duplicate-file block on every two-cardholder-type consolidated
 * upload (found in BG UAT 2026-07-25): group 2's first saveRows chunk always matched
 * group 1's own just-created sibling parent via the shared file checksum and hard-
 * blocked itself. saveRows now takes excludeUploadIds — sibling upload Ids already
 * created earlier in the same LWC session — and skips them in the duplicate check.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation per further BG UAT feedback (two records/two Process
 * buttons per file was exactly the scenario the 2026-07-24 split avoided, but BG wants
 * the single-record UX instead): a mixed-type file is no longer split into two suffixed
 * batch references — every row lands under ONE BatchReference__c/VisaBatchUpload__c.
 * Removed getJobStatus and sendCombinedAlerts (no more sequential sibling batches to
 * poll or consolidate — one file now runs as one VisaCardholderBatch execution, whose
 * finish() already sends one combined cap alert per BG-facing type). finalizeUpload's
 * suppressAlert param and saveRows' excludeUploadIds param are removed with them (both
 * existed only to support the two-sibling-batch choreography). getPreflight now takes
 * List<String> voucherTypes (every distinct type detected in the file) and returns
 * PreflightResult.capsByType — one cap/issuedCount/remainingSlots entry per type —
 * instead of a single flat cap for the one type a group used to represent.
 *
 * 2026-08-03: DigitalAlchemy
 * BG UAT feedback: voucherType now carries the short codes 'VIPP'/'VI' directly
 * (VisaBatchUploadConstants.TYPE_VISA_VIP_A/B), matching the LWC's own constants.
 *
 * 2026-08-20: DigitalAlchemy
 * getPreflight's cap ternary now uses VisaBatchUploadConstants.isVipA() instead of a
 * direct TYPE_VISA_VIP_A comparison — defense-in-depth consistency with the same fix
 * in VisaBatchUploadController/VisaCardholderBatch (legacy long-form CardholderType__c
 * values on historical data were being misclassified as VIPB). voucherTypes here is
 * always short-code today since the LWC validates client-side, so this path wasn't
 * actually reachable with legacy values, but keeping all three call sites identical
 * avoids relying on that being permanently true.
 *
 */
public with sharing class VisaBatchUploadCsvController {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Pre-upload checks for the selected file: programme cap position for every
     * cardholder type detected in the file, duplicate-file detection by checksum, and
     * whether the batch reference already has an upload (rows would merge into it).
     *
     * @param voucherTypes    every distinct cardholder type detected in the file (one
     *                        or both of 'VIPP' / 'VI' — single-record
     *                        consolidation means one file/reference may carry both)
     * @param fileChecksum    SHA-256 hex of the file, computed client-side
     * @param batchReference  BatchReference__c value found in the file
     * @return PreflightResult with a capsByType entry per type and warning payloads
     */
    @AuraEnabled
    public static PreflightResult getPreflight(List<String> voucherTypes, String fileChecksum, String batchReference) {
        try {
            PreflightResult result = new PreflightResult();

            if (voucherTypes != null) {
                for (String voucherType : voucherTypes) {
                    VoucherTypeCapInfo capInfo = new VoucherTypeCapInfo();
                    capInfo.voucherType    = voucherType;
                    capInfo.cap            = VisaBatchUploadConstants.isVipA(voucherType)
                        ? VisaBatchUploadConstants.VIPA_CAP
                        : VisaBatchUploadConstants.VIPB_CAP;
                    capInfo.issuedCount    = VisaCardholderBatch.queryIssuedCountStatic(voucherType);
                    capInfo.remainingSlots = capInfo.cap - capInfo.issuedCount;
                    result.capsByType.add(capInfo);
                }
            }

            if (String.isNotBlank(fileChecksum)) {
                for (VisaBatchUpload__c dup : VisaBatchUploadSelector.selectByFileChecksum(fileChecksum)) {
                    result.duplicateUploadNames.add(dup.Name + ' (' + dup.Status__c + ')');
                }
            }

            if (String.isNotBlank(batchReference)) {
                List<VisaBatchUpload__c> uploadsWithReference =
                    VisaBatchUploadSelector.selectByBatchReferences(new Set<String>{ batchReference });
                result.referenceInUse = !uploadsWithReference.isEmpty();
            }

            result.autoProcessEnabled = isAutoProcessEnabled();
            return result;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * Inserts one chunk of parsed CSV rows as Pending line items. The before-insert
     * trigger creates/links the VisaBatchUpload__c parent from BatchReference__c,
     * exactly as it does for Data Loader intake.
     *
     * Duplicate-file hard block (2026-07-09, per BG): the first chunk (uploadId null)
     * is rejected when any existing upload carries the same file checksum, and the
     * checksum is stamped on the parent immediately after that first chunk — not at
     * finalize — so a concurrent upload of the same file is blocked mid-flight.
     *
     * @param rows         parsed CSV rows (LWC chunks these well below CSV_MAX_ROWS_PER_SAVE)
     * @param fileChecksum SHA-256 hex of the source file, computed client-side
     * @param uploadId     null on the first chunk; the parent Id on subsequent chunks
     * @return SaveRowsResult with the parent upload Id and saved row count
     */
    @AuraEnabled
    public static SaveRowsResult saveRows(List<RowInput> rows, String fileChecksum, Id uploadId) {
        if (rows == null || rows.isEmpty()) {
            throw new AuraHandledException('No rows to save.');
        }
        if (rows.size() > VisaBatchUploadConstants.CSV_MAX_ROWS_PER_SAVE) {
            throw new AuraHandledException(
                'Too many rows in one call (' + rows.size() + '). Maximum is '
                + VisaBatchUploadConstants.CSV_MAX_ROWS_PER_SAVE + '.');
        }

        // Hard duplicate-file block — server-side so a bypassed/raced client check
        // still cannot ingest the same file twice. First chunk only: later chunks
        // legitimately match the checksum this call stamped.
        if (uploadId == null && String.isNotBlank(fileChecksum)) {
            List<String> duplicateNames = new List<String>();
            for (VisaBatchUpload__c dup : VisaBatchUploadSelector.selectByFileChecksum(fileChecksum)) {
                duplicateNames.add(dup.Name + ' (' + dup.Status__c + ')');
            }
            if (!duplicateNames.isEmpty()) {
                throw new AuraHandledException(String.format(
                    VisaBatchUploadConstants.ERROR_DUPLICATE_FILE,
                    new List<String>{ String.join(duplicateNames, ', ') }));
            }
        }

        try {
            List<VisaBatchUploadLineItem__c> items = new List<VisaBatchUploadLineItem__c>();
            for (RowInput row : rows) {
                items.add(new VisaBatchUploadLineItem__c(
                    BatchReference__c        = row.batchReference,
                    FirstName__c             = row.firstName,
                    LastName__c              = row.lastName,
                    Email__c                 = row.email,
                    CardholderType__c        = row.cardholderType,
                    IsEligibleForCompStay__c = row.eligibleForCompStay == true,
                    RowNumber__c             = row.rowNumber,
                    WithBanyanId__c          = row.withBanyanId,
                    Status__c                = VisaBatchUploadConstants.LINE_STATUS_PENDING
                ));
            }

            DatabaseUtils.insertSObjects(items, true);

            SaveRowsResult result = new SaveRowsResult();
            // The before-insert trigger stamps the parent lookup in the database only —
            // trigger field writes are not copied back to this in-memory list, so re-query.
            result.uploadId   = VisaBatchUploadLineItemSelector.selectById(items[0].Id).VisaBatchUpload__c;
            result.savedCount = items.size();

            // Stamp the checksum as soon as the parent exists (not at finalize) so a
            // concurrent upload of the same file hits the duplicate block above.
            if (uploadId == null && String.isNotBlank(fileChecksum) && result.uploadId != null) {
                DatabaseUtils.updateSObjects(
                    new List<VisaBatchUpload__c>{
                        new VisaBatchUpload__c(Id = result.uploadId, FileChecksum__c = fileChecksum)
                    },
                    true
                );
            }
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    /**
     * Stamps the file audit trail on the parent upload and, when the
     * AutoProcessOnUpload__c kill switch is on, launches the batch through the
     * shared guard-and-launch service. A guard rejection (e.g. another batch in
     * flight) is returned as a message, not thrown — the rows are safely saved
     * and the user can start manually via the Process Batch quick action.
     *
     * @param uploadId      parent VisaBatchUpload__c Id returned by saveRows
     * @param fileName      original CSV file name
     * @param fileRowCount  data rows counted in the file (excluding header)
     * @param fileChecksum  SHA-256 hex of the file
     * @return FinalizeResult with auto-start outcome
     */
    @AuraEnabled
    public static FinalizeResult finalizeUpload(Id uploadId, String fileName, Integer fileRowCount,
                                                String fileChecksum) {
        if (uploadId == null) {
            throw new AuraHandledException('uploadId is required.');
        }

        try {
            DatabaseUtils.updateSObjects(
                new List<VisaBatchUpload__c>{
                    new VisaBatchUpload__c(
                        Id               = uploadId,
                        FileName__c      = fileName,
                        FileRowCount__c  = fileRowCount,
                        FileChecksum__c  = fileChecksum
                    )
                },
                true
            );

            FinalizeResult result = new FinalizeResult();
            result.uploadId = uploadId;

            if (isAutoProcessEnabled()) {
                try {
                    result.jobId       = VisaBatchUploadService.startBatch(uploadId);
                    result.autoStarted = true;
                } catch (VisaBatchUploadService.VisaBatchUploadServiceException guardRejection) {
                    result.autoStarted = false;
                    result.message     = guardRejection.getMessage();
                }
            } else {
                result.autoStarted = false;
                result.message     = 'Auto-processing is disabled. Open the upload record and use Process Batch to start.';
            }
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Reads the hierarchy kill switch (TD §20.6); defaults to false when unset
    private static Boolean isAutoProcessEnabled() {
        VisaBatchUploadSetting__c setting = VisaBatchUploadSetting__c.getInstance();
        return setting != null && setting.AutoProcessOnUpload__c == true;
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * One parsed CSV data row, sent from the LWC.
     */
    public class RowInput {
        /** BatchReference__c grouping key from the file */
        @AuraEnabled public String  batchReference { get; set; }
        /** Cardholder first name */
        @AuraEnabled public String  firstName { get; set; }
        /** Cardholder last name */
        @AuraEnabled public String  lastName { get; set; }
        /** Cardholder email — required, validated client-side before send */
        @AuraEnabled public String  email { get; set; }
        /** 'VIPP' or 'VI' */
        @AuraEnabled public String  cardholderType { get; set; }
        /** Visa's comp-stay eligibility flag for this cardholder */
        @AuraEnabled public Boolean eligibleForCompStay { get; set; }
        /** 1-based data row number in the source file (audit / error reporting) */
        @AuraEnabled public Integer rowNumber { get; set; }
        /** Pre-assigned withBanyan ID from the file's WithBanyanId__c column, when present */
        @AuraEnabled public String  withBanyanId { get; set; }
    }

    /**
     * Pre-upload check payload for the confirmation screen.
     */
    public class PreflightResult {
        /** One cap/issuedCount/remainingSlots entry per distinct type detected in the file */
        @AuraEnabled public List<VoucherTypeCapInfo> capsByType { get; set; }
        /** Names of existing uploads with the same file checksum (duplicate-file warning) */
        @AuraEnabled public List<String> duplicateUploadNames { get; set; }
        /** True when the batch reference already has an upload — rows would merge into it */
        @AuraEnabled public Boolean      referenceInUse { get; set; }
        /** Current state of the AutoProcessOnUpload__c kill switch */
        @AuraEnabled public Boolean      autoProcessEnabled { get; set; }

        public PreflightResult() {
            this.capsByType           = new List<VoucherTypeCapInfo>();
            this.duplicateUploadNames = new List<String>();
            this.referenceInUse       = false;
            this.autoProcessEnabled   = false;
        }
    }

    /**
     * One cardholder type's programme cap position, part of PreflightResult.capsByType.
     */
    public class VoucherTypeCapInfo {
        /** 'VIPP' or 'VI' */
        @AuraEnabled public String  voucherType { get; set; }
        /** Programme cap for this type */
        @AuraEnabled public Integer cap { get; set; }
        /** Vouchers already issued programme-wide for this type */
        @AuraEnabled public Integer issuedCount { get; set; }
        /** cap - issuedCount */
        @AuraEnabled public Integer remainingSlots { get; set; }
    }

    /**
     * Result of one saveRows chunk.
     */
    public class SaveRowsResult {
        /** Parent VisaBatchUpload__c Id (trigger-created on the first chunk) */
        @AuraEnabled public Id      uploadId { get; set; }
        /** Rows inserted in this call */
        @AuraEnabled public Integer savedCount { get; set; }
    }

    /**
     * Outcome of finalizeUpload.
     */
    public class FinalizeResult {
        /** Parent VisaBatchUpload__c Id */
        @AuraEnabled public Id      uploadId { get; set; }
        /** True when the batch was auto-started through the shared service */
        @AuraEnabled public Boolean autoStarted { get; set; }
        /** AsyncApexJob Id when autoStarted */
        @AuraEnabled public String  jobId { get; set; }
        /** Reason the batch was not auto-started (kill switch off, guard rejection) */
        @AuraEnabled public String  message { get; set; }

        public FinalizeResult() {
            this.autoStarted = false;
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadCsvControllerException extends Exception {}
}
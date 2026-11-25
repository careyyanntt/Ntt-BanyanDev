/**
 * Reusable email notification helper for the Visa × withBanyan batch upload feature.
 * All alert emails include a direct Salesforce URL to the parent VisaBatchUpload__c record
 * so the BG team can navigate directly without searching.
 *
 * This service can be called by:
 * - VisaCardholderBatch
 *
 * Key Features:
 * - Cap-approaching alert with programme stats and direct record link
 * - Existing-member alert listing all detected cardholders with direct record link
 *
 * @group VisaPartnership
 * @see VisaCardholderBatch
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-03: DigitalAlchemy
 * Cap alert reworked to monitoring-only semantics (per BG): now also fires when the
 * cap is exceeded (was silently skipped via the remaining < 0 guard), with distinct
 * EXCEEDED subject/wording, and clarifies in the body that issuance is not blocked.
 *
 * 2026-07-06: DigitalAlchemy
 * Recipients switched to the NOTIFICATION_EMAILS list (BG recipients + temporary
 * outlook monitor kept through FULL sandbox testing only).
 *
 * 2026-07-10: DigitalAlchemy
 * Added sendBatchFailureAlert — shared failure notification for the nightly
 * maintenance batches (VoucherExpirationBatch, VisaTagRemovalBatch), reusing this
 * class's OWEA-aware sendEmail pipe rather than duplicating it.
 *
 * 2026-07-14: DigitalAlchemy
 * sendExistingMemberAlert now also lists Inactive Member rows, marked as skipped —
 * inactive/cancelled/suspended existing members receive no tag, tier match or
 * comp-night voucher (per BG 2026-07-14) but BG still reviews them in this email.
 *
 * 2026-07-16: DigitalAlchemy
 * sendEmail: OWEA lookup skipped when NOTIFICATION_SENDER_EMAIL is blank — blank now
 * explicitly means "send as the running user" (PROD has no verified OWEA).
 *
 * 2026-07-24: DigitalAlchemy
 * Added List<TypeAlertContext> overloads of sendCapAlertIfNeeded/sendExistingMemberAlert
 * for the split-and-suffix consolidated-file upload — a combined VIPP+VI file runs as
 * two single-type VisaCardholderBatch runs, and the LWC sends one email per alert kind
 * (not per batch) once both complete. Single-upload call sites are unchanged.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation, reversing the 2026-07-24 split-and-suffix design: a
 * mixed file now runs as ONE VisaCardholderBatch execution against ONE upload record,
 * which calls the List<CapAlertEntry> overload directly from finish() to combine both
 * types' cap alerts into one email — CapAlertEntry gained an explicit voucherType field
 * (previously the label came from entry.upload.VoucherType__c, which no longer reliably
 * identifies a single type now that one upload can be VoucherType__c = 'Mixed').
 * sendExistingMemberAlert's List<ExistingMemberEntry> overload and the ExistingMemberEntry
 * class are removed — they existed only for the split's per-batch consolidation, and the
 * single-upload sendExistingMemberAlert(upload, items) already lists each item's own
 * CardholderType__c per line, so it was always correct for a mixed upload with no change.
 *
 */
public with sharing class VisaBatchUploadNotificationUtils {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Sends a cap monitoring email when remaining slots fall at or below the alert
     * threshold — including once the cap has been exceeded (negative remaining).
     * No-op only while remaining slots are comfortably above the threshold.
     *
     * Per BG (2026-07-03) the cap is a notification threshold, not an enforcement
     * gate: issuance is never blocked; Visa controls eligibility via the upload file.
     */
    public static void sendCapAlertIfNeeded(VisaBatchUpload__c upload, Integer currentCount, Integer cap) {
        Integer remaining = cap - currentCount;
        if (remaining > VisaBatchUploadConstants.CAP_ALERT_THRESHOLD) {
            return;
        }
        Boolean exceeded = remaining < 0;

        String recordUrl = buildRecordUrl(upload.Id);
        String body =
            'This is an automated alert from Salesforce.\n\n' +
            'Voucher type  : ' + upload.VoucherType__c + '\n' +
            'Programme cap : ' + cap + '\n' +
            'Issued so far : ' + currentCount + '\n' +
            (exceeded
                ? 'Exceeded by   : ' + Math.abs(remaining) + '\n\n'
                : 'Remaining     : ' + remaining + '\n\n') +
            'View the Visa Batch Upload record:\n' + recordUrl + '\n\n' +
            'Note: the cap is a monitoring threshold only — voucher issuance is not blocked. ' +
            'Please coordinate with Visa on file eligibility if the numbers look wrong.';

        String subject = exceeded
            ? '[withBanyan] Voucher Cap EXCEEDED — ' + upload.VoucherType__c
            : '[withBanyan] Voucher Cap Alert — '    + upload.VoucherType__c;
        sendEmail(subject, body);
    }

    /**
     * Consolidated cap alert for the split-and-suffix upload — one email covering every
     * type that trips the alert threshold, instead of one email per type. No-op when no
     * entry trips the threshold (same guard as the single-upload overload, evaluated per
     * entry). batchLabel identifies the shared source file in the subject line.
     */
    public static void sendCapAlertIfNeeded(List<CapAlertEntry> entries, String batchLabel) {
        if (entries == null || entries.isEmpty()) return;

        List<String> blocks    = new List<String>();
        Boolean      anyExceeded = false;
        for (CapAlertEntry entry : entries) {
            Integer remaining = entry.cap - entry.currentCount;
            if (remaining > VisaBatchUploadConstants.CAP_ALERT_THRESHOLD) continue;
            Boolean exceeded = remaining < 0;
            anyExceeded = anyExceeded || exceeded;
            blocks.add(
                entry.voucherType + ':\n' +
                '  Programme cap : ' + entry.cap + '\n' +
                '  Issued so far : ' + entry.currentCount + '\n' +
                (exceeded
                    ? '  Exceeded by   : ' + Math.abs(remaining) + '\n'
                    : '  Remaining     : ' + remaining + '\n') +
                '  View record   : ' + buildRecordUrl(entry.upload.Id) + '\n'
            );
        }
        if (blocks.isEmpty()) return;

        String body =
            'This is an automated alert from Salesforce.\n\n' +
            String.join(blocks, '\n') + '\n' +
            'Note: the cap is a monitoring threshold only — voucher issuance is not blocked. ' +
            'Please coordinate with Visa on file eligibility if the numbers look wrong.';

        String subject = anyExceeded
            ? '[withBanyan] Voucher Cap EXCEEDED — ' + batchLabel
            : '[withBanyan] Voucher Cap Alert — '    + batchLabel;
        sendEmail(subject, body);
    }

    /**
     * Sends an alert listing all existing-member cardholders detected in this upload run,
     * with a link to the upload record.
     */
    public static void sendExistingMemberAlert(VisaBatchUpload__c upload,
                                               List<VisaBatchUploadLineItem__c> existingItems) {
        if (existingItems == null || existingItems.isEmpty()) return;

        String recordUrl = buildRecordUrl(upload.Id);
        String body =
            'The following cardholders already hold a withBanyan membership ' +
            'and were not re-enrolled:\n\n' + formatExistingMemberLines(existingItems) +
            '\nView the Visa Batch Upload record for full details:\n' + recordUrl + '\n\n' +
            'Please confirm whether any further action is required.';

        sendEmail('[withBanyan] Existing Members Detected — ' + upload.Name, body);
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    /**
     * Emails the BG recipients when a nightly maintenance batch finished with chunk
     * errors. Called from the batch's finish() — at that point the job row already
     * carries NumberOfErrors for failed execute() transactions. No-op when the job
     * completed cleanly (or cannot be read, e.g. mocked test context).
     */
    public static void sendBatchFailureAlert(Id jobId, String jobLabel) {
        AsyncApexJob job = AsyncApexJobSelector.selectBatchJobById(jobId);
        if (job == null || job.NumberOfErrors == null || job.NumberOfErrors == 0) {
            return;
        }
        String body =
            'This is an automated alert from Salesforce.\n\n' +
            'The nightly maintenance batch "' + jobLabel + '" finished with errors.\n\n' +
            'Batches with errors : ' + job.NumberOfErrors + ' of ' + job.TotalJobItems + '\n' +
            'Job status          : ' + job.Status + '\n' +
            (String.isNotBlank(job.ExtendedStatus) ? 'Detail              : ' + job.ExtendedStatus + '\n' : '') +
            '\nReview Setup → Apex Jobs (job Id ' + jobId + ') and the debug logs for the failed records. ' +
            'Rows that failed with partial-success DML remain unprocessed and will be retried on the next nightly run.';
        sendEmail('[withBanyan] Nightly batch finished with errors — ' + jobLabel, body);
    }

    private static String buildRecordUrl(Id recordId) {
        return URL.getOrgDomainUrl().toExternalForm() + '/' + recordId;
    }

    // Shared bullet-list formatter for both the single-upload and consolidated
    // existing-member alerts — identical wording either way.
    private static String formatExistingMemberLines(List<VisaBatchUploadLineItem__c> items) {
        String lines = '';
        for (VisaBatchUploadLineItem__c item : items) {
            // Inactive Member rows were skipped entirely (per BG 2026-07-14) — flag
            // them so BG can follow up with Visa on non-participating cardholders.
            lines += '  • ' + item.Email__c + ' (' + item.CardholderType__c + ')'
                + (item.Status__c == VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER
                    ? ' — member INACTIVE: skipped, no tag / tier match / voucher'
                    : '')
                + '\n';
        }
        return lines;
    }

    private static void sendEmail(String subject, String body) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        //Modified by DigitalAlchemy on 2026/07/06 -- multi-recipient list per BG lead
        mail.setToAddresses(VisaBatchUploadConstants.NOTIFICATION_EMAILS);
        mail.setSubject(subject);
        mail.setPlainTextBody(body);
        // Use an Org-Wide Email Address (SPF/DMARC-authorised domain) when one is
        // configured; a blank NOTIFICATION_SENDER_EMAIL means send as the RUNNING
        // USER — PROD has no verified OWEA (2026-07-16 release decision), so upload
        // alerts come from the upload initiator and nightly alerts from the scheduler user.
        if (String.isNotBlank(VisaBatchUploadConstants.NOTIFICATION_SENDER_EMAIL)) {
            List<OrgWideEmailAddress> owea = [
                SELECT Id FROM OrgWideEmailAddress
                WHERE Address = :VisaBatchUploadConstants.NOTIFICATION_SENDER_EMAIL
                LIMIT 1
            ];
            if (!owea.isEmpty()) {
                mail.setOrgWideEmailAddressId(owea[0].Id);
            }
        }
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * One type's cap-alert inputs for the consolidated sendCapAlertIfNeeded overload.
     * voucherType is explicit (2026-07-29) rather than read from upload.VoucherType__c —
     * a single VisaBatchUpload__c can now be 'Mixed', so the type label for each cap
     * entry must be passed by the caller, which knows which type each count belongs to.
     */
    public class CapAlertEntry {
        /** VisaBatchUpload__c parent — same record for every entry when consolidated */
        public VisaBatchUpload__c upload;
        /** Cardholder type this entry's cap numbers belong to */
        public String  voucherType;
        /** Vouchers issued so far for this type */
        public Integer currentCount;
        /** Programme cap for this type (500 VIPA / 1000 VIPB) */
        public Integer cap;

        public CapAlertEntry(VisaBatchUpload__c upload, String voucherType, Integer currentCount, Integer cap) {
            this.upload       = upload;
            this.voucherType  = voucherType;
            this.currentCount = currentCount;
            this.cap          = cap;
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadNotificationUtilsException extends Exception {}
}
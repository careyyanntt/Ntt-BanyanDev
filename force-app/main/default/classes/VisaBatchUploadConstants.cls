/**
 * Compile-time constants for the Visa × withBanyan cardholder batch upload feature.
 * Centralises all picklist values, cap thresholds, and notification addresses
 * so that changes are made in one place only.
 *
 * This service can be called by:
 * - VisaCardholderBatch
 * - VisaBatchUploadController
 * - VisaBatchUploadLineItemTriggerHandler
 * - VisaBatchUploadNotificationUtils
 *
 * Key Features:
 * - Parent VisaBatchUpload__c status picklist values
 * - Child VisaBatchUploadLineItem__c status picklist values
 * - Cardholder / voucher type picklist values
 * - Voucher cap thresholds
 * - Enrollment source tags (non-PMS/Employee Portal → Active member status)
 * - Notification email address
 *
 * @group VisaPartnership
 *
 * History:
 * 2026-10-12: DigitalAlchemy
 * Removed both personal addresses from the notification config. The temporary monitoring
 * recipient in NOTIFICATION_EMAILS is replaced by the shared banyansupport mailbox, keeping
 * a delivery-side monitor alongside the two BG addresses without tying it to one person.
 * NOTIFICATION_SENDER_EMAIL is blanked: the gmail
 * address it held was never used as a From address, only as a value guaranteed to match no
 * Org-Wide Email Address, and blank produces the same send-as-running-user behaviour while
 * saying so plainly. No behaviour change for recipients. A consistent From address still
 * requires BG to verify an address on their own domain first.
 *
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-06-23: DigitalAlchemy
 * Added FAST_TRACK_STAY_THRESHOLD_VIPB constant (2 qualifying nights) for the VISA VIP B promotion.
 *
 * 2026-07-03: DigitalAlchemy
 * TEMPORARY: NOTIFICATION_SENDER_EMAIL switched to gmail so alert emails send as the
 * running user instead of the digitalalchemy.asia OWEA (DMARC p=reject bounces).
 * Revert once the digitalalchemy.asia DKIM key is activated.
 *
 * 2026-07-03: DigitalAlchemy
 * Documented cap semantics per BG: caps are monitoring/notification thresholds only,
 * never enforcement gates. LINE_STATUS_CAP_REACHED marked legacy (no longer set).
 * Added BATCH_CLASS_NAME and ERROR_BATCH_ALREADY_RUNNING for the cross-upload
 * concurrency guard in VisaBatchUploadController.
 *
 * 2026-07-06: DigitalAlchemy
 * NOTIFICATION_EMAIL (single) replaced by NOTIFICATION_EMAILS (list) per BG lead:
 * actual BG recipients Jasmine.Tan@groupbanyan.com and ask.withbanyan@groupbanyan.com,
 * plus a temporary monitoring recipient retained through FULL sandbox testing only,
 * to be removed before PROD deployment.
 *
 * 2026-07-08: DigitalAlchemy
 * Guard-and-launch extraction (TD §20.2): BATCH_CHUNK_SIZE, ERROR_ALREADY_PROCESSING
 * and ERROR_ALREADY_COMPLETE moved here from inline controller strings. CSV direct
 * upload (TD §20.5): CSV_MAX_ROWS_PER_SAVE server-side chunk guard.
 *
 * 2026-07-10: DigitalAlchemy
 * BG demo feedback: ENROLL_SOURCE_PARTNER ('Partner') replaces the per-type enrollment
 * sources on new enrollments; TAG_VIPA / TAG_VIPB LoyaltyProgramMember.Tag__c values and
 * TAG_VALIDITY_YEARS added for the partner-tagging model (tags removed after 1 year by
 * VisaTagRemovalBatch). Comp-night voucher issuance notes for the new line-item audit fields.
 *
 * 2026-07-13: DigitalAlchemy
 * LINE_STATUS_CAP_REACHED removed per BG demo feedback — the 'Cap Reached' picklist value
 * was retired from VisaBatchUploadLineItem__c.Status__c in the same change (zero org rows).
 *
 * 2026-07-14: DigitalAlchemy
 * Existing-member rework per BG: added LINE_STATUS_INACTIVE_MEMBER and
 * INACTIVE_MEMBER_STATUSES — existing members whose MemberStatus is Inactive,
 * Cancelled or Suspended are skipped entirely (no tag, no tier match, no
 * comp-night voucher); their line item is marked 'Inactive Member'.
 * VOUCHER_NOTE_MEMBER_INACTIVE records the skip on the voucher audit fields.
 *
 * 2026-07-15: DigitalAlchemy
 * BG tier-calculation spec (2026-07-14): FAST_TRACK_WINDOW_MONTHS and
 * FAST_TRACK_FLOOR_DATE — the fast-track window is now MAX(activation + 6 months,
 * 31 Aug 2027) instead of tagging + 1 year. Tag expiry is re-anchored to
 * activation + 1 year on activation (tagging + 1 year remains the fallback for
 * members who never activate) — resolves the "exact expiry rule pending BG" note.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation per BG UAT feedback (the split-and-suffix design from
 * 2026-07-24 created two VisaBatchUpload__c parents per file — BG wants one record,
 * one Process button): added TYPE_MIXED for VisaBatchUpload__c.VoucherType__c when a
 * single upload's line items span both cardholder types.
 *
 * 2026-08-03: DigitalAlchemy
 * BG UAT feedback: TAG_VIPA reworded from 'Visa Infinite Privilege & Private' to
 * 'Visa Infinite Private & Privilege' (word order swap). Existing tagged members
 * are re-stamped by scripts/migrate_visa_tag_rename.apex.
 *
 * 2026-08-03: DigitalAlchemy
 * BG UAT feedback: TYPE_VISA_VIP_A / TYPE_VISA_VIP_B reworded from 'VISA VIP A' /
 * 'VISA VIP B' to the short codes 'VIPP' / 'VI', matching what the CSV file and
 * batch-reference suffixes already use. Forward-only per BG — existing
 * VisaBatchUploadLineItem__c.CardholderType__c / VisaBatchUpload__c.VoucherType__c
 * records keep their long-form values.
 *
 * 2026-08-20: DigitalAlchemy
 * Fixed VisaBatchUploadController.getUploadSummary() (Program Capacity Status panel)
 * showing the wrong cap/issuedCount for every existing upload in every org — every
 * historical line item still carries the pre-2026-08-03 long-form CardholderType__c
 * ('VISA VIP A'/'VISA VIP B'), and every type-keyed branch compared against the short
 * code only, so legacy rows always silently fell into the VIPB branch. Also affected
 * VisaCardholderBatch.isVipB() (live, reachable: found 4 Pending legacy-typed line
 * items in bg-partial that would have been mistagged/mistiered if reprocessed).
 * Added LEGACY_TYPE_VISA_VIP_A/B + isVipA() as the one shared check every call site
 * now uses instead of separately duplicating 'voucherType == TYPE_VISA_VIP_A'.
 *
 * 2026-08-24: DigitalAlchemy
 * Fixed a PROD upload (VBU-0018, 36 members incl. Jasmine-reported frank_feng0509@163.com)
 * that silently failed end-to-end — "Too many SOQL queries: 201" on both chunks, batch
 * counters showed partial success but zero line items actually linked to a member.
 * Root cause: BATCH_CHUNK_SIZE=20's DML-statement-only budget never accounted for SOQL —
 * ContactEmailQualityService (live in PROD since 2026-08-14) adds ~4-5 queries per Account
 * trigger firing, and EnrollmentUtils.processMemberEnrollment fires that trigger 3x per new
 * enrollee. Reduced to 5 (empirically verified safe even at 100% new-enrollee worst case).
 * See docs/rca/visa-batch-chunk-size-soql-limit-rca.md.
 * 
 * 2026-10-30: James Jiang - NTT DATA
 * update NOTIFICATION_EMAILS, remove DA's and add NTT's email group
 */
public with sharing class VisaBatchUploadConstants {

    // ─── Parent VisaBatchUpload__c Status ─────────────────────────────────────
    public static final String STATUS_PENDING              = 'Pending';
    public static final String STATUS_PROCESSING           = 'Processing';
    public static final String STATUS_COMPLETE             = 'Complete';
    public static final String STATUS_COMPLETE_WITH_ERRORS = 'Complete with Errors';

    // ─── Child VisaBatchUploadLineItem__c Status ──────────────────────────────
    public static final String LINE_STATUS_PENDING         = 'Pending';
    public static final String LINE_STATUS_ENROLLED        = 'Enrolled';
    public static final String LINE_STATUS_EXISTING_MEMBER = 'Existing Member';
    // Existing member whose MemberStatus is in INACTIVE_MEMBER_STATUSES — skipped
    // entirely per BG (2026-07-14): not a failure (never picked up by Reprocess),
    // just recorded for BG review. If the member reactivates they are processed
    // normally the next time they appear in a Visa file.
    public static final String LINE_STATUS_INACTIVE_MEMBER = 'Inactive Member';
    public static final String LINE_STATUS_FAILED          = 'Failed';
    // 'Cap Reached' picklist value + constant removed 2026-07-13 per BG demo feedback
    // (legacy since 2026-07-03; org verified zero rows carried the value).

    // ─── Cardholder / Voucher Types ───────────────────────────────────────────
    // Short-code naming (2026-08-03, BG UAT feedback) — matches the short codes BG's
    // CSV file and the upload LWC's batch-reference suffixes already use, so
    // CardholderType__c / VoucherType__c now store the same short form instead of
    // expanding to a long form nothing else in the file/UI uses.
    public static final String TYPE_VISA_VIP_A = 'VIPP';
    public static final String TYPE_VISA_VIP_B = 'VI';
    // Stamped on VisaBatchUpload__c.VoucherType__c when one upload's line items span
    // both cardholder types (2026-07-29 single-record consolidation) — cosmetic/label
    // only, VisaCardholderBatch always branches per line item's own CardholderType__c.
    public static final String TYPE_MIXED        = 'Mixed';
    // Legacy long-form values (pre-2026-08-03 short-code rename). The rename was
    // forward-only — existing VisaBatchUploadLineItem__c.CardholderType__c /
    // VisaBatchUpload__c.VoucherType__c records were never migrated, so every
    // historical row in every org still carries these. isVipA() below treats them
    // as equivalent to the current short codes so historical/legacy-typed rows are
    // never misclassified as the opposite cardholder type.
    public static final String LEGACY_TYPE_VISA_VIP_A = 'VISA VIP A';
    public static final String LEGACY_TYPE_VISA_VIP_B = 'VISA VIP B';

    // True when the given CardholderType__c/VoucherType__c value represents VIPA —
    // covers both the current short code and the legacy long-form value so every
    // type-keyed branch (cap lookup, tag assignment, fast-track eligibility) gives
    // the same answer regardless of when the row was created. Anything else
    // (including blank/unrecognized) is treated as VIPB, matching the previous
    // "not A means B" fallback semantics.
    public static Boolean isVipA(String cardholderType) {
        return cardholderType == TYPE_VISA_VIP_A || cardholderType == LEGACY_TYPE_VISA_VIP_A;
    }

    // ─── Voucher Caps & Alert Threshold ──────────────────────────────────────
    // Monitoring thresholds ONLY (per BG 2026-07-03): issuance is never blocked when
    // a cap is reached. The numbers drive the finish() notification email so BG can
    // flag over-issuance to Visa — eligibility control is Visa's responsibility via
    // the upload file's IsEligibleForCompStay flag.
    public static final Integer VIPA_CAP            = 500;
    public static final Integer VIPB_CAP            = 1000;
    public static final Integer CAP_ALERT_THRESHOLD = 50;

    // ─── Fast Track ───────────────────────────────────────────────────────────
    // VISA VIP B members qualify for Tier 2 (Explorer) after 2 qualifying nights
    // instead of the standard 4. The threshold is stored on LoyaltyTier.FastTrackThreshold__c
    // and must be seeded to 2 on the Tier 2 Explorer record after deployment.
    // This constant documents the expected seed value for reference.
    public static final Integer FAST_TRACK_STAY_THRESHOLD_VIPB = 2;
    // Fast-track window (BG tier-calculation spec, 2026-07-14): the 2 qualifying
    // nights must be completed by MAX(member activation date + 6 months, 31 Aug 2027).
    // VisaCardholderBatch stamps FastTrackExpiryDate__c = the floor at import time
    // (activation is unknown while the member is Pending); on activation,
    // LoyaltyProgramMemberTriggerHandler re-stamps MAX(activation + 6 months, floor).
    // The spec-derived activation deadline (29 Feb 2028 = floor + 6 months) is
    // enforced operationally by BG/Marketing Cloud — nothing gates on it here.
    public static final Integer FAST_TRACK_WINDOW_MONTHS = 6;
    public static final Date    FAST_TRACK_FLOOR_DATE    = Date.newInstance(2027, 8, 31);

    // ─── Enrollment Sources ───────────────────────────────────────────────────
    // Per BG demo feedback (2026-07-10): all Visa batch enrollments now carry
    // RegisterSource__c = 'Partner'; the cardholder tier is identified by the
    // Tag__c value instead (TAG_VIPA / TAG_VIPB below). 'Partner' is listed in
    // EnrollmentUtils.pendingStatusSources so members stay Pending Activation.
    public static final String ENROLL_SOURCE_PARTNER = 'Partner';
    // Legacy per-type sources (pre-2026-07-10) — still present on members enrolled
    // by earlier runs; no longer written by VisaCardholderBatch.
    public static final String ENROLL_SOURCE_VIPA = 'VISA VIP A';
    public static final String ENROLL_SOURCE_VIPB = 'VISA VIP B';

    // ─── Partner Tags (LoyaltyProgramMember.Tag__c) ───────────────────────────
    // Multi-select picklist values stamped by VisaCardholderBatch on every member
    // processed from a Visa file (new enrollments AND existing members). The VISA
    // orchestrator flow keys its member-type detection and the VISAMemberType
    // LPP input on these values. Removed after TAG_VALIDITY_YEARS by
    // VisaTagRemovalBatch (exact expiry rule pending BG confirmation — exact
    // 1 year from tagging for now, per BG 2026-07-10).
    public static final String  TAG_VIPA           = 'Visa Infinite Private & Privilege';
    public static final String  TAG_VIPB           = 'Visa Infinite';
    public static final Integer TAG_VALIDITY_YEARS = 1;

    // ─── Comp-Night Voucher Issuance Notes (line-item audit, finish()) ────────
    public static final String VOUCHER_NOTE_ISSUED =
        'Comp-night voucher issued by this run.';
    public static final String VOUCHER_NOTE_NOT_ELIGIBLE =
        'Not eligible for comp stay per the Visa file (IsEligibleForCompStay = false).';
    public static final String VOUCHER_NOTE_PREVIOUSLY_ISSUED =
        'Comp-night voucher was already issued before this run — existing voucher linked.';
    public static final String VOUCHER_NOTE_NOT_FOUND =
        'Eligible but no comp-night voucher found — verify the VISA Loyalty Program Process is Active, then reprocess this row.';
    public static final String VOUCHER_NOTE_MEMBER_INACTIVE =
        'Not issued — the member is inactive/cancelled/suspended and was skipped per BG (2026-07-14).';

    // ─── Loyalty Member Status ────────────────────────────────────────────────
    // Visa members start Pending so the Marketing Cloud Member Activation Journey
    // (EDM) triggers and the cardholder activates their own account.
    public static final String MEMBER_STATUS_PENDING = 'Pending';
    // Existing members in any of these statuses are skipped by VisaCardholderBatch
    // (per BG 2026-07-14): no tag, no tier match, no comp-night voucher — issuing
    // benefits to a non-participating member makes no sense. Pending Activation
    // members are NOT in this set: they are on their way to Active and keep the
    // normal existing-member treatment.
    public static final Set<String> INACTIVE_MEMBER_STATUSES = new Set<String>{
        'Inactive', 'Cancelled', 'Suspended'
    };

    // ─── Batch Processing ─────────────────────────────────────────────────────
    // Apex class name used by the cross-upload concurrency guard in
    // VisaBatchUploadService.startBatch.
    public static final String BATCH_CLASS_NAME = 'VisaCardholderBatch';
    public static final String ERROR_BATCH_ALREADY_RUNNING =
        'Another Visa batch run is still in progress. Please wait for it to complete before starting a new one.';
    // Chunk size 5 (reduced from 20, 2026-08-24 — see
    // docs/rca/visa-batch-chunk-size-soql-limit-rca.md). The old "20 × ~5 DML stays
    // under 150" reasoning covered DML statements only. It missed SOQL: each NEW
    // enrollment costs ~25 SOQL queries (EnrollmentUtils.processMemberEnrollment
    // issues 3 separate single-record Account DML statements, each re-firing the full
    // Account trigger — including ContactEmailQualityService.evaluate/
    // demoteSupersededSiblings, live in PROD since 2026-08-14, ~4-5 queries each,
    // times 2 trigger contexts, times 3 DML statements). A chunk of 20 all-new rows
    // needs ~500+ queries against the 200 async ceiling. Empirically measured
    // (Limits.getQueries() before/after a direct execute() call): ~17 fixed overhead
    // + ~25/new-enrollee row. 5 is the largest chunk size that stays safely under 200
    // even in the worst case (100% new enrollees, no existing members to skip the
    // expensive path) — verified via Database.executeBatch with 15 all-new rows across
    // 3 chunks at this size, 0 errors.
    public static final Integer BATCH_CHUNK_SIZE = 5;
    public static final String ERROR_ALREADY_PROCESSING =
        'This batch is already Processing. Please wait for it to complete.';
    public static final String ERROR_ALREADY_COMPLETE =
        'This batch is already Complete. Use Reprocess to re-run failed rows only.';

    // ─── CSV Direct Upload (TD §20.5) ─────────────────────────────────────────
    // Server-side guard on rows per saveRows call — the LWC chunks well below this.
    public static final Integer CSV_MAX_ROWS_PER_SAVE = 2000;
    // Duplicate files are hard-blocked (client preflight + server saveRows) to keep
    // enrollment data clean — re-uploading the same bytes would duplicate line items.
    public static final String ERROR_DUPLICATE_FILE =
        'This exact file has already been uploaded as {0}. Duplicate files are blocked to keep enrollment data clean. If a re-upload is genuinely required, delete or amend the previous upload record first.';

    // ─── Notification ─────────────────────────────────────────────────────────
    // Alert email recipients (TO addresses). BG recipients per lead (2026-07-06).
    //Modified by DigitalAlchemy on 2026/10/12 -- the temporary personal monitoring
    //recipient left over from FULL sandbox testing is replaced by the shared
    //banyansupport mailbox, so the delivery-side monitor survives people changing role.
    //Caveat worth knowing if an alert is ever reported missing: with no Org-Wide Email
    //Address configured, alerts send as the running user, so an upload run by a
    //digitalalchemy.asia user produces a same-domain From and To pair. That is the
    //combination most likely to be rejected or junked while digitalalchemy.asia DMARC
    //is p=reject with no active DKIM key. Alerts from groupbanyan.com users are unaffected.
    public static final List<String> NOTIFICATION_EMAILS = new List<String>{
        'Jasmine.Tan@groupbanyan.com',
        'ask.withbanyan@groupbanyan.com',
        'Banyan.notification@china.nttdata.com'
    };
    // Org-Wide Email Address used as the From address. Must match an address
    // verified in Setup → Email → Organization-Wide Email Addresses.
    //Modified by DigitalAlchemy on 2026/10/12 -- blanked. From 2026-07-03 this held a
    //personal gmail address, chosen precisely because it matches no OWEA: that makes
    //sendEmail fall through to the running user instead of the digitalalchemy.asia
    //OWEA, whose DMARC p=reject bounced every alert while that domain's DKIM key was
    //never activated. Blank reaches the same outcome more honestly — String.isNotBlank
    //short-circuits the OWEA lookup entirely, so no SOQL runs and the mail still sends
    //as the running user. Behaviour is unchanged by this edit.
    //To give alerts a single consistent From address, BG must first verify an address
    //on their own domain (e.g. noreply@groupbanyan.com) under Setup → Email →
    //Organization-Wide Email Addresses, then set it here. A groupbanyan.com sender also
    //sidesteps the digitalalchemy.asia DMARC problem rather than needing it fixed first.
    public static final String NOTIFICATION_SENDER_EMAIL  = 'salesforce-alerts@groupbanyan.com';

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaBatchUploadConstantsException extends Exception {}
}
/**
 * Batch job that processes Visa cardholder line items for the Visa × withBanyan partnership.
 * Iterates over pending VisaBatchUploadLineItem__c records for a given VisaBatchUpload__c,
 * enrolling new cardholders via EnrollmentUtils and flagging existing members for BG review.
 *
 * This service can be called by:
 * - VisaBatchUploadController (triggered via Process Batch quick action)
 *
 * Key Features:
 * - Enrolls new cardholders using EnrollmentUtils.processMemberEnrollment (same flow as EnrollmentListener)
 * - Detects existing members: Account.withBanyanMembership__pc != null AND
 *   Account.withBanyanMembership__pr.MembershipNumber != null
 * - Stamps CompStayEligible__c on enrolled members from the file's IsEligibleForCompStay__c flag
 *   (gates the comp-night voucher issuance flow — eligibility control is Visa's responsibility)
 * - Programme cap (500 VIPA / 1000 VIPB) is a MONITORING threshold only: issuance is never
 *   blocked; finish() emails BG when issuance approaches or exceeds the cap
 * - Sends existing-member alert email with direct record link on finish()
 * - Updates parent EnrolledCount__c, ExistingMemberCount__c, FailedCount__c on finish()
 *
 * Batch chunk size is set to 20 in VisaBatchUploadController.triggerBatch.
 * EnrollmentUtils.processMemberEnrollment issues ~5 DML statements per record;
 * 20 × 5 = 100 plus overhead keeps each execute() within the 150-statement limit.
 *
 * @group VisaPartnership
 * @see VisaBatchUploadController
 * @see VisaBatchUploadLineItemTriggerHandler
 * @see EnrollmentUtils
 * @see AccountSelector
 *
 * History:
 * 2026-09-07: DigitalAlchemy
 * finish() now recomputes EnrolledCount__c/ExistingMemberCount__c/FailedCount__c (and the
 * derived Status__c) from every line item on the upload instead of the run's in-memory tallies.
 * start() scopes a run to Pending/Failed rows, so a reprocess previously overwrote the parent
 * summary with counts describing only the reprocessed rows — VBU-0022 went from 111/589/1 to
 * 1/0/0 against 701 total rows. The tallies still drive the per-run cap alert, which is
 * correctly about what this run issued.
 *
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-06-23: DigitalAlchemy
 * Stamps FastTrackEligible__c = true and FastTrackExpiryDate__c = today + 1 year on enrolled
 * VISA VIP B LoyaltyProgramMember records to activate the fast-track promotion.
 * Threshold value lives on LoyaltyTier.FastTrackThreshold__c (seed value: 2 nights).
 *
 * 2026-06-25: DigitalAlchemy
 * queryIssuedCountStatic now resolves the VoucherDefinition by name and counts
 * active Vouchers via VoucherSelector instead of returning a static 0 placeholder.
 * Moved cap-breach alert from execute() to finish() to prevent duplicate emails
 * when a large upload crosses the threshold across multiple chunks.
 *
 * 2026-07-03: DigitalAlchemy
 * Per BG: the cap is a notification threshold, not an enforcement gate. Removed the
 * cap gate and slot reservation from execute() (rows are never marked Cap Reached);
 * finish() now queries a fresh issued count and alerts even when the cap is exceeded.
 * Enrolled members are stamped with CompStayEligible__c from the file's
 * IsEligibleForCompStay__c flag so the voucher issuance flow can gate on it.
 *
 * 2026-07-10: DigitalAlchemy
 * BG demo feedback rework:
 * - Enrollment source is now 'Partner' (ENROLL_SOURCE_PARTNER); the cardholder tier is
 *   carried on LoyaltyProgramMember.Tag__c (TAG_VIPA / TAG_VIPB) with TagExpiryDate__c
 *   = today + 1 year. The orchestrator flow keys member-type detection on the tag.
 * - Existing members are no longer skipped entirely: they are tagged and, when the file
 *   marks them comp-stay eligible, CompStayEligible__c is stamped on their EXISTING
 *   LoyaltyProgramMember so the orchestrator issues the comp-night voucher without
 *   re-enrollment. LoyaltyMember__c is linked on their line items.
 * - finish() stamps the comp-night voucher audit on every processed line item:
 *   CompNightVoucherIssued__c, CompNightVoucherNote__c (why / why not), and the
 *   Voucher__c lookup to the issued voucher record.
 *
 * 2026-07-13: DigitalAlchemy
 * Fixed enrollment failure for existing non-member accounts: execute() now re-queries
 * them with the full field set (AccountSelector.selectAccountByIds) before handing them
 * to EnrollmentUtils. The narrow selectPersonAccountsByEmails row caused
 * System.SObjectException on Account.Description in createNewAccountRecord's clone path
 * and would have stripped unqueried guest data from the cloned account.
 *
 * 2026-07-14: DigitalAlchemy
 * Existing-member scope rework (per BG round-3 feedback):
 * - Existing members whose MemberStatus is Inactive/Cancelled/Suspended are skipped
 *   entirely — no tag, no tier match, no comp-night voucher. Their line item is marked
 *   'Inactive Member' (never re-run by Reprocess) and flagged in the existing-member
 *   alert email; the voucher audit records VOUCHER_NOTE_MEMBER_INACTIVE.
 * - Existing (active) VIPB members at Tier 1 now receive the fast-track flag —
 *   the fast track only eases the Tier 1 → Tier 2 step, so Tier 2+ members are not
 *   stamped. Current tier resolved via LoyaltyMembershipSelector.selectLoyaltyMemberTiers.
 * - Existing (active) VIPA members now receive the Tier-3 status match: the orchestrator
 *   flow routes them off the Tag change alone (Partner gate dropped) with a current-tier
 *   guard so Tier 3/4 members are never downgraded. RegisterSource remains untouched —
 *   it is an audit field and must never be overwritten by this feature.
 *
 * 2026-07-15: DigitalAlchemy
 * BG tier-calculation spec (2026-07-14):
 * - FastTrackExpiryDate__c is now stamped with the 31 Aug 2027 floor instead of
 *   today + 1 year — activation is unknown at import (members are Pending);
 *   LoyaltyProgramMemberTriggerHandler re-stamps MAX(activation + 6 months, floor)
 *   when the member activates.
 * - Import-time VIPB Tier-2 evaluation: members fast-track-stamped by this run are
 *   put through LoyaltyMembershipService.TierCalculation at the end of execute() —
 *   a member who already holds 2 qualifying nights (cloned accounts inherit the
 *   guest's reparented reservation history) upgrades to Tier 2 immediately instead
 *   of waiting for their next check-out.
 *
 * 2026-07-15: DigitalAlchemy
 * Registration-history tracking per BG: the existing-member path now stamps
 * LastRegisterSource__c = 'Partner', LastRegisterSourceType__c = 'Visa' and
 * LastRegisterDate__c = today on the member's existing LPM, recording the Visa
 * re-enrollment attempt while RegisterSource__c / RegisterSourceType__c keep the
 * original channel (audit fields, never overwritten). Skipped Inactive Member rows
 * receive no member update at all, unchanged.
 *
 * 2026-07-22: DigitalAlchemy
 * Fixed duplicate-member bug for guests with multiple Person Accounts sharing an
 * email (docs/rca/visa-batch-duplicate-member-multi-account-rca.md): existing-member
 * detection now scans ALL Accounts AccountSelector.selectPersonAccountsByEmails
 * returns per email (it used to collapse to one, silently dropping the member
 * Account) instead of just whichever one survived the old single-value map.
 * Revised same day (Weber-approved) to match on email only, no name check — a Visa
 * file name differing from the record on file must not create a duplicate member;
 * the existing member's name stays authoritative. Aligns with the Member Portal
 * self-registration matching design (email-only, existing member's name wins).
 * New helpers: findExistingMember, firstNonMemberAccount.
 *
 * 2026-07-24: DigitalAlchemy
 * Added a suppressAlert constructor overload for the split-and-suffix consolidated-file
 * upload (BG feedback): when a combined VIPP+VI file runs as two single-type batches,
 * finish() skips its own cap/existing-member emails so the LWC can send one combined
 * alert per kind after both batches complete, instead of one email per batch.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation, reversing the 2026-07-24 split-and-suffix design per
 * further BG UAT feedback (two records/two Process buttons for one file was exactly
 * the scenario the split avoided, but BG wants the single-record UX instead): removed
 * the suppressAlert constructor overload — no longer needed since a mixed file now
 * runs as ONE VisaCardholderBatch execution against ONE VisaBatchUpload__c. All
 * isVipA/isVipB-driven behavior (tag value, fast-track eligibility, Tier-2 import-time
 * eval) moved from a single upload-level flag read once in execute() to per-line-item
 * branching on CardholderType__c via the new isVipB()/tagValueFor() helpers — the field
 * was already queried in start(), so no new SOQL. finish()'s cap alert now evaluates
 * every distinct type actually present in the run's scope (tracked via the new
 * processedTypes Stateful field) instead of a single upload-level type, and always
 * fires (no more suppressAlert guard) — combining into one email via the existing
 * List<CapAlertEntry> overload when both types are present, exactly the multi-type
 * consolidation VisaBatchUploadNotificationUtils already supported.
 *
 * 2026-08-20: DigitalAlchemy
 * Fixed VISA CSV upload cap counters always showing 0 issued / full remaining slots
 * in bg-prod and bg-full (both types): queryIssuedCountStatic and
 * stampCompNightVoucherAudit looked up the VoucherDefinition by Name, but the live
 * Name values were renamed via Setup UI on 2026-08-03 in those two orgs (bg-partial
 * was untouched) — VoucherDefinition is org data, not a deployable metadata
 * component, so the rename left no trace for our retrieve/deploy pipeline to catch.
 * Both methods now resolve the VoucherDefinition by CodePrefix
 * (VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA/VIPB) instead, which is stamped
 * into every issued Voucher.VoucherCode and has stayed identical across every org.
 *
 * 2026-08-20: DigitalAlchemy
 * VoucherTriggerHandler.afterInsert now skips its WMP push while running inside Batch
 * Apex (System.isBatch()) to stop the queueable-limit collision that was rolling back
 * comp-night voucher issuance (docs/rca/visa-comp-night-voucher-queueable-limit-rca.md).
 * That means vouchers created during this batch's execute() no longer get an instant
 * WMP notification. finish() now re-fires it once for anything this run left unsynced —
 * confirmed via sandbox probe that finish() gets its own fresh queueable allowance even
 * though System.isBatch() still reports true there, so a single enqueueJob call succeeds.
 * See stampCompNightVoucherAudit / retryWMPNotificationForRun.
 *
 * 2026-10-22: DigitalAlchemy
 * A non-member Account is now reused for a first-time enrolment only when its First Name
 * and Last Name match the line item's (case-insensitive) as well as the email; otherwise a
 * fresh Account is built from the file. Email-only reuse cloned the newest non-member
 * Account sharing the email, so a cardholder whose email is shared with a family member or
 * booker was enrolled on that person's Account, inheriting their name and stays. Same rule
 * as the Member Portal fix of 2026-10-21 (Weber: exact match, 2026-10-21). Existing-member
 * detection is unchanged and stays email-only. The per-email chosen Account is also cleared
 * when a later line for the same email does not match, so it can never be applied to a
 * different cardholder's line.
 *
 */
public with sharing class VisaCardholderBatch implements Database.Batchable<SObject>, Database.Stateful {

    // ─── Public API ──────────────────────────────────────────────────────────

    private Id       uploadId;
    private Integer  enrolledCount;
    private Integer  existingCount;
    private Integer  failedCount;
    // Captured at enqueue time — finish() uses it to tell vouchers issued by THIS run
    // apart from comp-night vouchers a member already held from an earlier upload.
    private DateTime runStartedAt;
    // Distinct CardholderType__c values seen across every execute() chunk of this run
    // (2026-07-29, single-record consolidation) — finish() alerts on the cap for each
    // type actually present instead of a single upload-level type, since one upload can
    // now hold both VIPA and VIPB line items.
    private Set<String> processedTypes;

    public VisaCardholderBatch(Id uploadId) {
        this.uploadId       = uploadId;
        this.enrolledCount  = 0;
        this.existingCount  = 0;
        this.failedCount    = 0;
        this.runStartedAt   = DateTime.now();
        this.processedTypes = new Set<String>();
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Email__c, FirstName__c, LastName__c, WithBanyanId__c,
                   IsEligibleForCompStay__c, CardholderType__c, Status__c,
                   Description__c, Account__c, LoyaltyMember__c,
                   VisaBatchUpload__c
            FROM VisaBatchUploadLineItem__c
            WHERE VisaBatchUpload__c = :this.uploadId
            AND   Status__c IN (:VisaBatchUploadConstants.LINE_STATUS_PENDING,
                                :VisaBatchUploadConstants.LINE_STATUS_FAILED)
        ]);
    }

    public void execute(Database.BatchableContext bc, List<VisaBatchUploadLineItem__c> scope) {
        VisaBatchUpload__c upload = VisaBatchUploadSelector.selectById(this.uploadId);

        // ─── Collect incoming emails ──────────────────────────────────────────
        Set<String> incomingEmails = new Set<String>();
        for (VisaBatchUploadLineItem__c item : scope) {
            if (String.isNotBlank(item.Email__c)) {
                incomingEmails.add(item.Email__c.toLowerCase());
            }
        }

        // PersonAccounts keyed by lowercased email, ALL candidates per email (a guest can
        // have more than one Person Account sharing an email — see
        // docs/rca/visa-batch-duplicate-member-multi-account-rca.md). Per-item resolution
        // below picks:
        //   • existing member    (withBanyanMembership__pc + MembershipNumber both non-null),
        //                          matched on email only — no name check (Weber-approved,
        //                          2026-07-22): a Visa file name differing from the record on
        //                          file must not create a duplicate member.
        //   • non-member account (Account exists but no membership — cloned by EnrollmentUtils;
        //                          reused only when First/Last Name also match the line item.
        //                          Modified by DigitalAlchemy on 2026/10/22 -- was email-only,
        //                          which cloned a family member's or booker's Account sharing
        //                          the email. A name mismatch now builds a fresh Account.)
        //   • no account at all  (no candidates, or no name match — EnrollmentUtils inserts a
        //                          fresh PersonAccount built from the line item)
        Map<String, List<Account>> accountsByEmail =
            AccountSelector.selectPersonAccountsByEmails(incomingEmails);

        // ─── Per-item derivations (per BG 2026-07-10, per-item since 2026-07-29) ──
        // All enrollments register as 'Partner'; the cardholder tier is carried on
        // LoyaltyProgramMember.Tag__c, valid for 1 year from tagging. isVipB()/
        // tagValueFor() below read each item's OWN CardholderType__c — a single upload
        // can now hold both VIPA and VIPB line items (single-record consolidation).
        Date tagExpiry = Date.today().addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS);
        // LPM updates keyed by member Id — covers newly enrolled members (tag +
        // fast-track + comp-stay) and existing members (tag + comp-stay only), and
        // collapses duplicate emails within the chunk to a single update per member.
        Map<Id, LoyaltyProgramMember> memberUpdateById = new Map<Id, LoyaltyProgramMember>();

        // ─── First pass: categorise each item ────────────────────────────────
        List<VisaBatchUploadLineItem__c> itemsToUpdate  = new List<VisaBatchUploadLineItem__c>();
        Map<String, VisaBatchUploadLineItem__c> enrollmentQueue    = new Map<String, VisaBatchUploadLineItem__c>();
        Map<String, Account>                    nonMemberAccByEmail = new Map<String, Account>();
        // Existing active members on a VIPB upload — their current tier is resolved
        // after the loop to decide the Tier-1 fast-track stamp (per BG 2026-07-14).
        Set<Id> vipbExistingMemberIds = new Set<Id>();
        Map<Id, Id> existingAccountIdByMemberId = new Map<Id, Id>();
        // Accounts of members fast-track-stamped by this run — evaluated for the
        // immediate Tier-2 upgrade at the end of execute() (BG spec 2026-07-14).
        Set<Id> tierEvalAccountIds = new Set<Id>();

        for (VisaBatchUploadLineItem__c item : scope) {
            // Tracked regardless of outcome (enrolled/existing/failed) — mirrors the
            // pre-2026-07-29 cap alert, which fired for the upload's declared type
            // every finish() call independent of what this run actually processed.
            if (String.isNotBlank(item.CardholderType__c)) {
                this.processedTypes.add(item.CardholderType__c);
            }
            String emailKey = item.Email__c != null ? item.Email__c.toLowerCase() : null;

            if (String.isBlank(emailKey)) {
                item.Status__c      = VisaBatchUploadConstants.LINE_STATUS_FAILED;
                item.Description__c = 'Email is blank — cannot process.';
                this.failedCount++;
                itemsToUpdate.add(item);
                continue;
            }

            List<Account> candidates  = accountsByEmail.get(emailKey);
            Account       existing    = findExistingMember(candidates);

            if (existing != null) {
                // Inactive/cancelled/suspended existing members are skipped entirely
                // (per BG 2026-07-14): issuing a voucher or tier upgrade to a
                // non-participating member makes no sense. Marked 'Inactive Member'
                // (not Failed — Reprocess must not retry them); they are processed
                // normally if they reactivate and appear in a future Visa file.
                if (VisaBatchUploadConstants.INACTIVE_MEMBER_STATUSES
                        .contains(existing.withBanyanMembership__pr.MemberStatus)) {
                    item.Status__c        = VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER;
                    item.Account__c       = existing.Id;
                    item.LoyaltyMember__c = existing.withBanyanMembership__pc;
                    item.Description__c   = 'Account already holds a withBanyan membership but the member is '
                        + existing.withBanyanMembership__pr.MemberStatus
                        + ' — skipped: not tagged, no tier status match, no comp-night voucher (per BG 2026-07-14).';
                    this.existingCount++;
                    itemsToUpdate.add(item);
                    continue;
                }

                item.Status__c        = VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER;
                item.Account__c       = existing.Id;
                item.LoyaltyMember__c = existing.withBanyanMembership__pc;
                item.Description__c   = 'Account already holds a withBanyan membership — not re-enrolled. '
                    + 'Member tagged as Visa cardholder'
                    + (item.IsEligibleForCompStay__c == true
                        ? '; comp-stay eligibility stamped for voucher issuance.'
                        : '.');
                // Existing members are not re-enrolled, but per BG (2026-07-10) they are
                // tagged and still receive the comp-night voucher: stamping
                // CompStayEligible__c on their EXISTING member fires the orchestrator's
                // ISCHANGED update path exactly once. Since 2026-07-14 the orchestrator
                // also routes them into the Tier-3 status match off the Tag change alone,
                // guarded by their current tier (no downgrade for Tier 3/4 members).
                // RegisterSource stays untouched — it is an audit field recording the
                // original enrollment channel and must never be overwritten here.
                LoyaltyProgramMember existingUpdate = new LoyaltyProgramMember(
                    Id               = existing.withBanyanMembership__pc,
                    Tag__c           = mergeTagValue(existing.withBanyanMembership__pr.Tag__c,
                                                      tagValueFor(item.CardholderType__c)),
                    TagExpiryDate__c = tagExpiry,
                    // Registration-history tracking (2026-07-15 per BG): the Visa
                    // re-enrollment attempt is recorded on the Last* fields only —
                    // RegisterSource__c / RegisterSourceType__c / RegisterDate__c keep
                    // the member's ORIGINAL channel untouched (audit fields).
                    LastRegisterSource__c     = VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER,
                    LastRegisterSourceType__c = LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA,
                    LastRegisterDate__c       = Date.today()
                );
                if (item.IsEligibleForCompStay__c == true) {
                    existingUpdate.CompStayEligible__c = true;
                }
                if (isVipB(item.CardholderType__c)) {
                    vipbExistingMemberIds.add(existingUpdate.Id);
                    existingAccountIdByMemberId.put(existingUpdate.Id, existing.Id);
                }
                memberUpdateById.put(existingUpdate.Id, existingUpdate);
                this.existingCount++;
                itemsToUpdate.add(item);
                continue;
            }

            // Queue for enrollment. No cap gate here — per BG (2026-07-03) the cap is a
            // monitoring threshold only; eligibility control is Visa's responsibility.
            enrollmentQueue.put(emailKey, item);
            //Modified by DigitalAlchemy on 2026/10/22 -- reuse only a name-matched Account, and
            //always clear the previous choice for this email first. enrollmentQueue keeps only the
            //LAST line per email, so a choice left behind by an earlier line (e.g. a same-day
            //re-upload merged into this upload plus a reprocess) must never be applied to it.
            nonMemberAccByEmail.remove(emailKey);
            Account nonMember = firstNonMemberAccount(candidates, item.FirstName__c, item.LastName__c);
            if (nonMember != null) {
                nonMemberAccByEmail.put(emailKey, nonMember);
            }
        }

        // Existing VIPB members at Tier 1 also get the fast-track flag (per BG
        // 2026-07-14): the fast track only lowers the Tier 1 → Tier 2 stay threshold,
        // so members already at Tier 2 or above gain nothing and are not stamped.
        // New enrollments are stamped inline below — they always start below Tier 2.
        if (!vipbExistingMemberIds.isEmpty()) {
            for (LoyaltyMemberTier memberTier :
                    LoyaltyMembershipSelector.selectLoyaltyMemberTiers(vipbExistingMemberIds)) {
                if (memberTier.LoyaltyTier != null
                        && memberTier.LoyaltyTier.SequenceNumber == 1
                        && memberUpdateById.containsKey(memberTier.LoyaltyMemberId)) {
                    LoyaltyProgramMember pendingUpdate = memberUpdateById.get(memberTier.LoyaltyMemberId);
                    pendingUpdate.FastTrackEligible__c   = true;
                    // Floor date at import (BG spec 2026-07-14) — existing members are
                    // already Active so no activation-time extension will follow.
                    pendingUpdate.FastTrackExpiryDate__c = VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE;
                    tierEvalAccountIds.add(existingAccountIdByMemberId.get(memberTier.LoyaltyMemberId));
                }
            }
        }

        // Re-query non-member accounts with the FULL field set before enrollment.
        // selectPersonAccountsByEmails is a narrow query (email + membership fields only);
        // EnrollmentUtils.createNewAccountRecord clones the account and reads fields not in
        // that query (Description, UnifyRecordId__c) — on a narrow row that throws
        // System.SObjectException: row was retrieved via SOQL without querying the requested
        // field, and even without the exception the clone would silently drop the guest's
        // remaining data (phone, address, preferences).
        if (!nonMemberAccByEmail.isEmpty()) {
            Set<Id> nonMemberAccountIds = new Set<Id>();
            for (Account narrow : nonMemberAccByEmail.values()) {
                nonMemberAccountIds.add(narrow.Id);
            }
            for (Account full : AccountSelector.selectAccountByIds(nonMemberAccountIds)) {
                if (String.isNotBlank(full.PersonEmail)) {
                    nonMemberAccByEmail.put(full.PersonEmail.toLowerCase(), full);
                }
            }
        }

        // ─── Second pass: enroll queued items ────────────────────────────────
        // All Visa batch enrollments register as 'Partner' (per BG 2026-07-10);
        // the VIPA/VIPB distinction is carried on the member Tag__c instead.
        String enrollmentSource = VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER;

        // emailKey → ContactId, for the post-loop batch Contact → Account resolution
        Map<String, Id> contactIdByEmailKey = new Map<String, Id>();

        for (String emailKey : enrollmentQueue.keySet()) {
            VisaBatchUploadLineItem__c item = enrollmentQueue.get(emailKey);

            // Pass existing non-member Account for EnrollmentUtils to clone,
            // or build a fresh PersonAccount that EnrollmentUtils will insert.
            Account accountToEnroll = nonMemberAccByEmail.containsKey(emailKey)
                ? nonMemberAccByEmail.get(emailKey)
                : buildPersonAccount(item);

            try {
                LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
                    accountToEnroll, enrollmentSource, null, null
                );
                item.Status__c        = VisaBatchUploadConstants.LINE_STATUS_ENROLLED;
                item.LoyaltyMember__c = member.Id;
                item.Description__c   = 'Enrolled. Membership: ' + member.MembershipNumber;
                this.enrolledCount++;
                if (member.ContactId != null) {
                    contactIdByEmailKey.put(emailKey, member.ContactId);
                }
                // Stamp promo state in one post-enrollment update. The Visa tag is
                // always stamped: the orchestrator flow detects the member type from it
                // (tag changed from blank, 2026-07-14: Partner gate dropped so existing
                // members route too) and runs the tier-guarded Tier-3 match and the
                // comp-stay voucher chain.
                LoyaltyProgramMember memberUpdate = new LoyaltyProgramMember(
                    Id               = member.Id,
                    Tag__c           = tagValueFor(item.CardholderType__c),
                    TagExpiryDate__c = tagExpiry
                );
                if (isVipB(item.CardholderType__c)) {
                    memberUpdate.FastTrackEligible__c   = true;
                    // Floor date at import (BG spec 2026-07-14): the member is Pending,
                    // so their activation date is unknown; the LPM trigger handler
                    // re-stamps MAX(activation + 6 months, floor) when they activate.
                    memberUpdate.FastTrackExpiryDate__c = VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE;
                }
                if (item.IsEligibleForCompStay__c == true) {
                    memberUpdate.CompStayEligible__c = true;
                }
                memberUpdateById.put(memberUpdate.Id, memberUpdate);
            } catch (Exception ex) {
                item.Status__c      = VisaBatchUploadConstants.LINE_STATUS_FAILED;
                item.Description__c = ('Enrollment failed: ' + ex.getMessage()).abbreviate(32000);
                this.failedCount++;
            }
            itemsToUpdate.add(item);
        }

        if (!memberUpdateById.isEmpty()) {
            DatabaseUtils.updateSObjects(memberUpdateById.values(), false);
        }

        // ─── Resolve ContactId → AccountId for enrolled items (one SOQL) ──────
        // member.ContactId is the PersonContact of the NEW Account (whether cloned or fresh).
        // Querying Contact.AccountId avoids having to thread the new Account Id through the
        // EnrollmentUtils call chain, and correctly handles both the new-account and clone cases.
        if (!contactIdByEmailKey.isEmpty()) {
            Set<Id> cIds = new Set<Id>(contactIdByEmailKey.values());
            Map<Id, Id> accountIdByContactId = new Map<Id, Id>();
            for (Contact c : [SELECT Id, AccountId FROM Contact WHERE Id IN :cIds]) {
                accountIdByContactId.put(c.Id, c.AccountId);
            }
            for (String emailKey : contactIdByEmailKey.keySet()) {
                Id accountId = accountIdByContactId.get(contactIdByEmailKey.get(emailKey));
                if (accountId != null) {
                    enrollmentQueue.get(emailKey).Account__c = accountId;
                }
            }
        }

        // Newly enrolled VIPB members were fast-track-stamped above — queue their
        // (resolved) accounts for the import-time Tier-2 evaluation too. Per-item type
        // check (2026-07-29) since one upload can now hold both cardholder types.
        for (VisaBatchUploadLineItem__c item : enrollmentQueue.values()) {
            if (item.Status__c == VisaBatchUploadConstants.LINE_STATUS_ENROLLED
                    && item.Account__c != null
                    && isVipB(item.CardholderType__c)) {
                tierEvalAccountIds.add(item.Account__c);
            }
        }

        if (!itemsToUpdate.isEmpty()) {
            DatabaseUtils.updateSObjects(itemsToUpdate, false);
        }

        // ─── Import-time VIPB Tier-2 evaluation (BG spec 2026-07-14) ─────────
        // "Have 2 qualified nights & Tier 1 -> Upgrade to Tier 2" at bulk import:
        // fast-track-stamped members may already hold enough qualifying stays, so the
        // same TierCalculation that runs at check-out is invoked here instead of
        // waiting for the next stay. Full reuse — the fast-track threshold override,
        // ReasonForChange stamping and tier vouchers behave exactly as at check-out.
        // Runs AFTER the member DML above so the calculation sees the stamped flags.
        List<LoyaltyMembershipService.AccountTierChange> tierEvalScopes =
            buildTierEvalScopes(tierEvalAccountIds);
        if (!tierEvalScopes.isEmpty() && !System.Test.isRunningTest()) {
            try {
                new LoyaltyMembershipService.TierCalculation(tierEvalScopes).execute();
            } catch (Exception ex) {
                // A tier-evaluation failure must not fail the enrollment rows — the
                // member simply upgrades on their next check-out instead (same
                // calculation, same inputs, same outcome).
                System.debug(LoggingLevel.WARN,
                    'VisaCardholderBatch: import-time Tier-2 evaluation failed — ' + ex.getMessage());
            }
        }

    }

    // Null-safe read from the per-status count map — a status with no rows is simply absent
    // from the GROUP BY result rather than present with a zero.
    @TestVisible
    private static Integer statusCount(Map<String, Integer> countsByStatus, String status) {
        if (countsByStatus == null) return 0;
        Integer count = countsByStatus.get(status);
        return count == null ? 0 : count;
    }

    public void finish(Database.BatchableContext bc) {
        VisaBatchUpload__c upload = VisaBatchUploadSelector.selectById(this.uploadId);

        //Modified by DigitalAlchemy on 2026/09/07 -- recompute the summary from every line item
        //on the upload rather than from this run's in-memory tallies. start() scopes a run to
        //Pending/Failed rows only, so a reprocess counts just those: reprocessing the single
        //failed row of VBU-0022 overwrote 111/589/1 with 1/0/0 against 701 total rows, leaving
        //the parent record contradicting its own line items. The tallies still drive the
        //per-run cap alert below, which is genuinely about what this run issued.
        Map<String, Integer> countsByStatus = VisaBatchUploadLineItemSelector.countByStatusForUploadId(this.uploadId);
        Integer totalEnrolled = statusCount(countsByStatus, VisaBatchUploadConstants.LINE_STATUS_ENROLLED);
        Integer totalExisting = statusCount(countsByStatus, VisaBatchUploadConstants.LINE_STATUS_EXISTING_MEMBER)
                              + statusCount(countsByStatus, VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER);
        Integer totalFailed   = statusCount(countsByStatus, VisaBatchUploadConstants.LINE_STATUS_FAILED);

        upload.EnrolledCount__c       = totalEnrolled;
        upload.ExistingMemberCount__c = totalExisting;
        upload.FailedCount__c         = totalFailed;
        upload.Status__c              = totalFailed > 0
            ? VisaBatchUploadConstants.STATUS_COMPLETE_WITH_ERRORS
            : VisaBatchUploadConstants.STATUS_COMPLETE;

        DatabaseUtils.updateSObjects(new List<VisaBatchUpload__c>{ upload }, true);

        // Monitoring-only cap alert (per BG 2026-07-03): nudges BG when issuance
        // approaches or exceeds the cap; never blocks issuance. The count is queried
        // fresh here so it includes vouchers issued during this run — voucher creation
        // happens in-transaction via the LoyaltyProgramMember after-save flow.
        // One entry per distinct type this run actually processed (2026-07-29, single-
        // record consolidation — a mixed upload alerts on BOTH caps in one combined
        // email via the List<CapAlertEntry> overload, instead of one email per type).
        if (!this.processedTypes.isEmpty()) {
            List<VisaBatchUploadNotificationUtils.CapAlertEntry> capEntries =
                new List<VisaBatchUploadNotificationUtils.CapAlertEntry>();
            for (String voucherType : this.processedTypes) {
                Integer cap = VisaBatchUploadConstants.isVipA(voucherType)
                    ? VisaBatchUploadConstants.VIPA_CAP
                    : VisaBatchUploadConstants.VIPB_CAP;
                capEntries.add(new VisaBatchUploadNotificationUtils.CapAlertEntry(
                    upload, voucherType, queryIssuedCountStatic(voucherType), cap));
            }
            VisaBatchUploadNotificationUtils.sendCapAlertIfNeeded(capEntries, upload.Name);

            if (this.existingCount > 0) {
                List<VisaBatchUploadLineItem__c> existingItems =
                    VisaBatchUploadLineItemSelector.selectExistingMembersByUploadId(this.uploadId);
                VisaBatchUploadNotificationUtils.sendExistingMemberAlert(upload, existingItems);
            }
        }

        // Per BG (2026-07-10): every processed row records whether the comp-night
        // voucher was issued, why, and links the voucher record for one-click review.
        Set<Id> processedMemberIds = stampCompNightVoucherAudit();

        // 2026-08-20: VoucherTriggerHandler.afterInsert skips the instant WMP push while
        // running inside Batch Apex to avoid the queueable-limit collision documented in
        // docs/rca/visa-comp-night-voucher-queueable-limit-rca.md. Re-fire it here for
        // anything this run left unsynced — finish() gets its own fresh queueable
        // allowance, so this succeeds where a retry from inside execute() could not.
        retryWMPNotificationForRun(processedMemberIds);
    }

    /**
     * Stamps CompNightVoucherIssued__c / CompNightVoucherNote__c / Voucher__c on every
     * Enrolled, Existing Member and Inactive Member line item of this upload
     * (Inactive Member rows just record the skip reason). Voucher issuance happens
     * in-transaction during execute() (LPM after-save flow → VISA Loyalty Program
     * Process), so by finish() time the vouchers exist and can be re-queried.
     * Vouchers created before runStartedAt are linked but noted as previously issued.
     * Returns the set of member Ids processed by this run, reused by
     * retryWMPNotificationForRun so it doesn't have to re-query the line items.
     */
    private Set<Id> stampCompNightVoucherAudit() {
        List<VisaBatchUploadLineItem__c> items =
            VisaBatchUploadLineItemSelector.selectProcessedByUploadId(this.uploadId);
        if (items.isEmpty()) return new Set<Id>();

        Set<Id> memberIds = new Set<Id>();
        for (VisaBatchUploadLineItem__c item : items) {
            if (item.LoyaltyMember__c != null) {
                memberIds.add(item.LoyaltyMember__c);
            }
        }

        // Latest comp-night voucher per member (query is CreatedDate DESC — keep first seen)
        Map<Id, Voucher> voucherByMemberId = new Map<Id, Voucher>();
        for (Voucher issued : VoucherSelector.selectByMemberIdsAndDefinitionCodePrefixes(
                memberIds,
                new Set<String>{ VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA,
                                 VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPB })) {
            if (!voucherByMemberId.containsKey(issued.LoyaltyProgramMemberId)) {
                voucherByMemberId.put(issued.LoyaltyProgramMemberId, issued);
            }
        }

        List<VisaBatchUploadLineItem__c> itemsToUpdate = new List<VisaBatchUploadLineItem__c>();
        for (VisaBatchUploadLineItem__c item : items) {
            Voucher issued = item.LoyaltyMember__c != null
                ? voucherByMemberId.get(item.LoyaltyMember__c)
                : null;

            // Inactive Member rows were skipped in execute() (per BG 2026-07-14) —
            // record the reason first and never link a voucher the member may still
            // hold from an earlier upload.
            if (item.Status__c == VisaBatchUploadConstants.LINE_STATUS_INACTIVE_MEMBER) {
                item.CompNightVoucherIssued__c = false;
                item.CompNightVoucherNote__c   = VisaBatchUploadConstants.VOUCHER_NOTE_MEMBER_INACTIVE;
                item.Voucher__c                = null;
                itemsToUpdate.add(item);
                continue;
            }

            if (item.IsEligibleForCompStay__c != true) {
                item.CompNightVoucherIssued__c = false;
                item.CompNightVoucherNote__c   = VisaBatchUploadConstants.VOUCHER_NOTE_NOT_ELIGIBLE;
                item.Voucher__c                = null;
            } else if (issued == null) {
                item.CompNightVoucherIssued__c = false;
                item.CompNightVoucherNote__c   = VisaBatchUploadConstants.VOUCHER_NOTE_NOT_FOUND;
                item.Voucher__c                = null;
            } else {
                item.CompNightVoucherIssued__c = true;
                item.Voucher__c                = issued.Id;
                // A voucher older than this run means the member already held one
                // (e.g. existing member who was comp-stay eligible before this upload).
                item.CompNightVoucherNote__c   = issued.CreatedDate >= this.runStartedAt
                    ? VisaBatchUploadConstants.VOUCHER_NOTE_ISSUED
                    : VisaBatchUploadConstants.VOUCHER_NOTE_PREVIOUSLY_ISSUED;
            }
            itemsToUpdate.add(item);
        }
        DatabaseUtils.updateSObjects(itemsToUpdate, false);
        return memberIds;
    }

    /**
     * Re-fires the WMP delivery push for any Voucher belonging to this run's members
     * that VoucherTriggerHandler.afterInsert skipped while VisaCardholderBatch.execute()
     * was running (System.isBatch() guard — docs/rca/visa-comp-night-voucher-queueable-limit-rca.md).
     * Covers Tier 3 reward vouchers as well as comp-night vouchers, since both are
     * created in-transaction during execute() and both are subject to the same skip.
     * finish() runs as its own transaction with a fresh queueable allowance, so a single
     * enqueueJob call here succeeds where a retry from inside execute() could not.
     */
    private void retryWMPNotificationForRun(Set<Id> memberIds) {
        if (memberIds == null || memberIds.isEmpty()) return;
        if (!TriggerActivation.getInstance().VOUCHER_TRIGGER.isNotifyToWMP) return;

        Set<Id> unsyncedVoucherIds = new Map<Id, Voucher>([
            SELECT Id
            FROM Voucher
            WHERE LoyaltyProgramMemberId IN :memberIds
            AND LoyaltyProgramMember.Contact.MobilePhone != null
            AND Is_Synced_To_WMP__c = false
            AND Status = 'Issued'
            AND CreatedDate >= :this.runStartedAt
        ]).keySet();

        if (!unsyncedVoucherIds.isEmpty()) {
            System.enqueueJob(new VoucherDeliveryQueueable(unsyncedVoucherIds, 0));
        }
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    /**
     * Per-item VIPA/VIPB check (2026-07-29, single-record consolidation — replaces the
     * old upload-level isVipB flag now that one upload can hold both cardholder types).
     * "Not A means B" mirrors the previous upload-level fallback exactly: a blank or
     * unrecognized CardholderType__c defaults to VIPB, same as before. Delegates to
     * VisaBatchUploadConstants.isVipA() (2026-08-20) so legacy long-form values on
     * historical line items are recognized as VIPA instead of falling through to VIPB.
     */
    @TestVisible
    private static Boolean isVipB(String cardholderType) {
        return !VisaBatchUploadConstants.isVipA(cardholderType);
    }

    /** Partner tag value for the item's cardholder type (TAG_VIPA / TAG_VIPB). */
    @TestVisible
    private static String tagValueFor(String cardholderType) {
        return isVipB(cardholderType) ? VisaBatchUploadConstants.TAG_VIPB : VisaBatchUploadConstants.TAG_VIPA;
    }

    /**
     * Existing-member definition:
     *   Account.withBanyanMembership__pc != null
     *   AND Account.withBanyanMembership__pr.MembershipNumber != null
     */
    private static Boolean isExistingMember(Account acc) {
        return acc != null
            && acc.withBanyanMembership__pc != null
            && acc.withBanyanMembership__pr != null
            && String.isNotBlank(acc.withBanyanMembership__pr.MembershipNumber);
    }

    /**
     * Finds the existing-member Account among ALL Person Accounts sharing the line item's
     * email — not just whichever one happened to survive the old single-value map (the
     * 2026-07-22 duplicate-member bug, see
     * docs/rca/visa-batch-duplicate-member-multi-account-rca.md). Email-only, no name check
     * (per Weber-approved design, 2026-07-22): a Visa file name that differs from the name
     * already on record must not cause a duplicate member — the existing member's name is
     * authoritative and is never overwritten here. Candidates arrive ordered CreatedDate
     * DESC (AccountSelector.selectPersonAccountsByEmails), so if more than one candidate
     * happens to hold a membership, the most recently created one wins.
     */
    @TestVisible
    private static Account findExistingMember(List<Account> candidates) {
        if (candidates == null) return null;
        for (Account acc : candidates) {
            if (isExistingMember(acc)) {
                return acc;
            }
        }
        return null;
    }

    /**
     * First non-member Account among candidates whose First Name and Last Name match the
     * cardholder's (case-insensitive, surrounding spaces ignored), used to clone/reuse for a
     * first-time enrollment. Candidates arrive CreatedDate DESC, so the newest name-matched
     * Account wins. Returns null when no non-member Account carries the cardholder's name, so
     * the caller builds a fresh Account from the file instead of cloning someone else's
     * (e.g. a family member or booker sharing the email). Unlike findExistingMember, which
     * stays email-only, this reuse must be name-matched: cloning transfers the source
     * Account's name and stays to the new member.
     */
    @TestVisible
    private static Account firstNonMemberAccount(List<Account> candidates, String firstName, String lastName) {
        if (candidates == null) return null;
        for (Account acc : candidates) {
            if (!isExistingMember(acc) && namesMatch(acc, firstName, lastName)) return acc;
        }
        return null;
    }

    // Exact name comparison for firstNonMemberAccount: case-insensitive and ignoring leading
    // or trailing spaces, nothing looser (Weber, 2026-10-21: exact match). A blank name on
    // either side never matches.
    private static Boolean namesMatch(Account acc, String firstName, String lastName) {
        if (String.isBlank(firstName) || String.isBlank(lastName)
                || String.isBlank(acc.FirstName) || String.isBlank(acc.LastName)) {
            return false;
        }
        return acc.FirstName.trim().equalsIgnoreCase(firstName.trim())
            && acc.LastName.trim().equalsIgnoreCase(lastName.trim());
    }

    /**
     * Builds the TierCalculation scopes for the import-time VIPB Tier-2 evaluation.
     * Re-queries the accounts with the full dynamic field set (TierCalculation reads
     * PersonContactId + the stay/spend stat fields) and wraps each in a real-time
     * AccountTierChange (not a new-year evaluation, not a Rongxing activation).
     */
    @TestVisible
    private static List<LoyaltyMembershipService.AccountTierChange> buildTierEvalScopes(Set<Id> accountIds) {
        List<LoyaltyMembershipService.AccountTierChange> scopes =
            new List<LoyaltyMembershipService.AccountTierChange>();
        if (accountIds.isEmpty()) return scopes;
        for (Account acc : AccountSelector.selectAccountByIds(accountIds)) {
            scopes.add(new LoyaltyMembershipService.AccountTierChange(acc, false, false));
        }
        return scopes;
    }

    /**
     * Adds a value to a multi-select picklist string (semicolon-separated) without
     * duplicating it or dropping tags the member already carries.
     */
    private static String mergeTagValue(String currentTags, String newTag) {
        if (String.isBlank(currentTags)) return newTag;
        for (String existingTag : currentTags.split(';')) {
            if (existingTag.trim() == newTag) return currentTags;
        }
        return currentTags + ';' + newTag;
    }

    /**
     * Builds an unsaved PersonAccount from a line item for first-time Visa cardholders.
     * EnrollmentUtils.processMemberEnrollment inserts it when Account.Id is null.
     */
    private static Account buildPersonAccount(VisaBatchUploadLineItem__c item) {
        Id personAccountRTId = Schema.SObjectType.Account
            .getRecordTypeInfosByDeveloperName()
            .get('PersonAccount')
            .getRecordTypeId();
        return new Account(
            RecordTypeId = personAccountRTId,
            FirstName    = item.FirstName__c,
            LastName     = String.isNotBlank(item.LastName__c) ? item.LastName__c : 'Unknown',
            PersonEmail  = item.Email__c
        );
    }

    // Returns the total active vouchers issued for the given type across ALL uploads.
    // Used by execute() (first chunk cap baseline) and VisaBatchUploadController.getUploadSummary().
    public static Integer queryIssuedCountStatic(String voucherType) {
        String codePrefix = VisaBatchUploadConstants.isVipA(voucherType)
            ? VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPA
            : VoucherConstants.VOUCHER_DEF_CODE_PREFIX_VIPB;
        VoucherDefinition def = VoucherSelector.selectVoucherDefinitionByCodePrefix(codePrefix);
        if (def == null) return 0;
        return VoucherSelector.countIssuedByDefinitionId(def.Id);
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class VisaCardholderBatchException extends Exception {}
}
/**
 * Static strings and configuration for the SequenceNumber__c generic counter mechanism.
 * Centralizes sequence-key construction so callers never build a SequenceKey__c value
 * by hand — key format must stay consistent for the FOR UPDATE lookup in
 * SequenceNumberSelector to serialize correctly.
 *
 * This class can be called by:
 * - VoucherTriggerHandler (VoucherCode generation)
 * - LoyaltyMembershipService (MembershipNumber generation)
 *
 * Key Features:
 * - Namespaced key builders per consumer (voucherKey, memberKey)
 * - Shared retry-attempt bound for lock-wait / duplicate-insert-race handling
 *
 * @group Loyalty
 * @see SequenceNumberSelector
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version — introduced as part of the permanent fix for the unlocked
 * MAX()+1 duplicate-value defect shared by Voucher.VoucherCode and
 * LoyaltyProgramMember.MembershipNumber generation (docs/td/voucher-issuance-technical-design.md,
 * docs/rca/pms-enrollment-duplicate-lpm-rca.md).
 *
 */
public with sharing class SequenceNumberConstants {

    // ─── Public API ──────────────────────────────────────────────────────────

    public static final String NAMESPACE_VOUCHER = 'Voucher';
    public static final String NAMESPACE_MEMBER  = 'Member';

    // Bound on retry attempts for both the FOR UPDATE lock-wait (UNABLE_TO_LOCK_ROW)
    // and the insert-then-retry fallback when two transactions race to seed the same
    // missing sequence row (DUPLICATE_VALUE) — mirrors EnrollmentUtils.MAX_RETRY_ATTEMPTS.
    public static final Integer MAX_RETRY_ATTEMPTS = 3;

    // Builds the SequenceKey__c for a Voucher code sequence, keyed by the fully
    // resolved code prefix (post {YY}/{MM} token substitution), e.g. "Voucher:RU26".
    public static String voucherKey(String resolvedPrefix) {
        return NAMESPACE_VOUCHER + ':' + resolvedPrefix;
    }

    // Builds the SequenceKey__c for a MembershipNumber sequence, keyed by the
    // resolved "WB" + 2-digit-year prefix, e.g. "Member:WB26".
    public static String memberKey(String yearPrefix) {
        return NAMESPACE_MEMBER + ':' + yearPrefix;
    }
}
/**
 * Constants for the LoyaltyMemberTier object.
 * Centralises every static string tied to LoyaltyMemberTier — ReasonForChange values
 * written by the tier calculation engine and by the VISA Tier Processing loyalty
 * program process — so no magic strings live in service or trigger handler classes.
 *
 * This class can be referenced by:
 * - LoyaltyMembershipService (TierCalculation)
 * - LoyaltyMemberTierTriggerHandler
 *
 * Key Features:
 * - ReasonForChange values for tier changes driven by stay/spend recalculation
 * - ReasonForChange marker written by the "VISA Tier Processing" LPP (ChangeMemberTier action)
 *
 * @group Loyalty
 * @see LoyaltyMembershipService
 * @see LoyaltyMemberTierTriggerHandler
 *
 * History:
 * 2026-07-07: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-13: DigitalAlchemy
 * REASON_VIPA_STATUS_MATCH renamed to 'Visa Infinite Private & Privilege - Status Match'
 * per BG demo feedback (was 'VISA VIP A Status Match'). The LPP ChangeMemberTier action
 * parameter in withBanyan.loyaltyProgramSetup was updated in the same change.
 *
 * 2026-07-13: DigitalAlchemy
 * Added REASON_VIPB_FAST_TRACK ('Visa Infinite - Fast Track') — stamped by TierCalculation
 * on fast-track-achieved upgrades per BG demo feedback (second round, same day).
 *
 */
public with sharing class LoyaltyMemberTierConstants {

    // ReasonForChange written by TierCalculation for stay/spend-driven changes
    public static final String REASON_PAST_ACTIVITIES    = 'Based on Past Activities or Tier.';

    // ReasonForChange written by the "VISA Tier Processing" loyalty program process
    // (ChangeMemberTier action) when a VISA VIP A member is status-matched to Tier 3.
    // Compared with String.contains() because org rows carry literal quotes around the
    // value from the LPP action parameter.
    // Renamed per BG demo feedback (was 'VISA VIP A Status Match' before 2026-07-13).
    public static final String REASON_VIPA_STATUS_MATCH  = 'Visa Infinite Private & Privilege - Status Match';

    // ReasonForChange written by TierCalculation when a VIPB member's upgrade was achieved
    // through the fast-track threshold (LoyaltyTier.FastTrackThreshold__c) rather than the
    // standard stay/spend minimums. Per BG demo feedback (2026-07-13, second round).
    public static final String REASON_VIPB_FAST_TRACK    = 'Visa Infinite - Fast Track';

    // ─── Exception ───────────────────────────────────────────────────────────

    public class LoyaltyMemberTierConstantsException extends Exception {}
}
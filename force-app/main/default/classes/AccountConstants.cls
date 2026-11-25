/**
 * Static strings tied to the Account object — record ownership types and any other
 * Account-specific literals used in dynamic logic.
 *
 * This service can be called by:
 * - RegistrationAccountService
 * - AccountSelector
 *
 * Key Features:
 * - Owner.UserType literal for distinguishing internal (Standard) ownership from portal
 *   ownership.
 *
 * @group Account
 * @see RegistrationAccountService
 *
 * History:
 * 2026-08-12: DigitalAlchemy
 * Initial version — added while building the portal-owned-Account registration guard
 * (RegistrationAccountService.ensureInternalAccountOwner).
 *
 * 2026-08-12: DigitalAlchemy
 * Removed INTERNAL_FALLBACK_OWNER_PROFILE — a hardcoded Apex constant meant renaming or
 * replacing the fallback owner User required a code deploy. Moved to
 * System_Parameter__mdt.Default.Registration_Fallback_Owner__c, a declaratively-editable value,
 * per house convention (this org already uses System_Parameter__mdt for exactly this kind of
 * org-tunable config).
 *
 */
public with sharing class AccountConstants {

    // ─── Public API ──────────────────────────────────────────────────────────

    // ─── Constants ───────────────────────────────────────────────────────────

    // Owner.UserType value for an internal (non-portal, non-guest) Salesforce user.
    public static final String OWNER_USER_TYPE_STANDARD = 'Standard';
}
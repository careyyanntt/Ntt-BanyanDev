/**
 * Resolves a safe record owner for Accounts created or repaired during enrollment.
 * Centralises the owner-validity tests that previously lived only inside
 * RegistrationAccountService.ensureInternalAccountOwner, so the enrollment clone path applies
 * the same rules instead of the member portal being the only channel that checks anything.
 *
 * Two distinct platform constraints are modelled separately, because they bind at different
 * moments and conflating them would reassign ownership far more widely than needed:
 *
 * - isActiveOwner       : Salesforce rejects any DML whose OwnerId is an inactive User
 *                         (INACTIVE_OWNER_OR_USER). This binds on every Account insert/update,
 *                         so it is the only test the enrollment clone path needs.
 * - isPortalCapableOwner: additionally requires an internal (Standard) owner holding a Role.
 *                         This binds only when a portal User is later created under the Account
 *                         ("portal account owner must have a role"), so it stays scoped to the
 *                         member portal registration guard.
 *
 * Applying the portal-capable test to the clone path would move ownership away from active
 * owners that merely lack a Role — legitimate today for hotel and integration users — for a
 * constraint those records never hit. Keeping them apart means each path enforces exactly what
 * the platform will enforce on it.
 *
 * This service can be called by:
 * - EnrollmentUtils (clone path in createNewAccountRecord)
 * - RegistrationAccountService (ensureInternalAccountOwner)
 *
 * Key Features:
 * - isActiveOwner + getFallbackOwnerId: callers keep an active owner as-is and substitute the
 *   owner configured in System_Parameter__mdt.Default.Registration_Fallback_Owner__c only when the
 *   existing owner is positively known to be deactivated.
 * - Transaction-scoped caching so a batch chunk resolving many Accounts issues one User query
 *   per distinct candidate owner rather than one per record.
 * - Throws rather than silently substituting when the fallback owner is missing or unresolvable,
 *   so a config gap surfaces in logging instead of quietly assigning ownership somewhere unintended.
 *
 * @group Account
 * @see RegistrationAccountService
 * @see EnrollmentUtils
 *
 * History:
 * 2026-09-05: DigitalAlchemy
 * Initial version. Built after a VISA batch enrollment failed with INACTIVE_OWNER_OR_USER:
 * EnrollmentUtils.createNewAccountRecord clones an existing Account when one is matched, and
 * the clone carried the source Account's OwnerId onto the insert without checking the owner was
 * still active. The source Account was one of a large population owned by an integration User
 * that had since been deactivated.
 *
 */
public without sharing class AccountOwnerService {

    // ─── Public API ──────────────────────────────────────────────────────────

    /**
     * Whether the User behind an OwnerId is still active, and therefore still valid to carry on
     * a DML. Result is cached per transaction: a batch chunk enrolling several guests who share
     * an owner resolves that owner once rather than once per record.
     *
     * @param ownerId User Id to test; null returns false
     * @return true when the User exists and is active
     */
    public static Boolean isActiveOwner(Id ownerId) {
        if (ownerId == null) return false;
        if (activeOwnerCache.containsKey(ownerId)) return activeOwnerCache.get(ownerId);

        Boolean isActive = false;
        List<User> owners = UserSelector.selectOwnerEligibilityByIds(new Set<Id>{ ownerId });
        if (!owners.isEmpty()) {
            isActive = owners.get(0).IsActive == true;
        }
        activeOwnerCache.put(ownerId, isActive);
        return isActive;
    }

    /**
     * Whether the given owner can also stand as the Account owner when a portal User is created
     * beneath it. Stricter than isActiveOwner: the platform additionally rejects a portal-type
     * owner and a role-less owner at that point.
     *
     * The IsActive leg is the one added on 2026-09-05. ensureInternalAccountOwner previously
     * checked only UserType and UserRoleId, so a deactivated owner that still held a Role passed
     * as valid; the deactivated owner behind the VISA batch failure was caught by that check only
     * because it happened to hold no Role at all.
     *
     * Takes the User rather than an Id so callers can reuse Owner fields already queried
     * alongside the Account instead of issuing a second User query for the same record.
     *
     * @param owner User with IsActive, UserType and UserRoleId populated; null returns false
     * @return true when the User is active, internal (Standard), and holds a Role
     */
    public static Boolean isPortalCapableOwner(User owner) {
        if (owner == null) return false;
        Boolean isActive    = owner.IsActive == true;
        Boolean isInternal  = owner.UserType == AccountConstants.OWNER_USER_TYPE_STANDARD;
        Boolean hasUserRole = owner.UserRoleId != null;
        return isActive && isInternal && hasUserRole;
    }

    /**
     * Resolves the configured fallback owner, cached per transaction.
     * Throws rather than returning null so a config gap (fallback owner renamed, deactivated, or
     * its Profile renamed) is reported by the caller's error handling instead of leaving the
     * record to fail later with a less traceable platform error.
     *
     * @return the fallback owner User's Id
     * @throws AccountUtils.CustomException when unconfigured or not resolvable to an active User
     */
    public static Id getFallbackOwnerId() {
        if (cachedFallbackOwnerId != null) return cachedFallbackOwnerId;

        String fallbackOwnerName = System_Parameter__mdt.getInstance('Default').Registration_Fallback_Owner__c;
        if (String.isBlank(fallbackOwnerName)) {
            throw new AccountUtils.CustomException(
                'No registration fallback owner configured (System_Parameter__mdt.Default.Registration_Fallback_Owner__c is blank).'
            );
        }

        // Profile.Name alone is not enough to land on a specific User — this org can have more
        // than one active User sharing a Profile (e.g. 'Integration User WMP' shares the
        // 'Integration User' profile). Filtering on both Profile.Name and Name pins this to the
        // one intended fallback owner — the configured value is used for both, since the
        // intended fallback owner's Profile Name and User Name are the same string.
        List<User> fallbackOwners = UserSelector.selectActiveUserByProfileAndName(fallbackOwnerName, fallbackOwnerName);
        if (fallbackOwners.isEmpty()) {
            throw new AccountUtils.CustomException(
                'Configured registration fallback owner "' + fallbackOwnerName + '" was not found as an active User (check System_Parameter__mdt.Default.Registration_Fallback_Owner__c — the User may have been renamed, deactivated, or its Profile renamed).'
            );
        }

        cachedFallbackOwnerId = fallbackOwners.get(0).Id;
        return cachedFallbackOwnerId;
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    // Transaction-scoped caches. VisaCardholderBatch processes its line items in chunks and calls
    // into the enrollment path once per cardholder, so without these a chunk would issue one User
    // query per record for what is nearly always the same handful of owners.
    @TestVisible
    private static Map<Id, Boolean> activeOwnerCache = new Map<Id, Boolean>();
    @TestVisible
    private static Id cachedFallbackOwnerId;
}
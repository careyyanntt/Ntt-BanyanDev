/**
 * @description Service class for managing Account operations during registration
 * @author Refactored Architecture
 *
 * History:
 * 2026-09-05: DigitalAlchemy
 * ensureInternalAccountOwner's owner test and fallback-owner resolution moved into
 * AccountOwnerService so the enrollment clone path (EnrollmentUtils.createNewAccountRecord)
 * applies the same rule. The extracted test adds the IsActive leg this method never had, which
 * had left a deactivated-but-role-holding owner passing as valid.
 *
 * 2026-07-27: DigitalAlchemy
 * Duplicate-member fix (Weber-approved design, Member Portal self-registration —
 * see docs/td/enrollment-member-portal-technical-design.md): getOrCreateAccount now matches
 * by email only (AccountSelector.selectPersonAccountsByEmails) instead of exact
 * FirstName+LastName+Email — a name typed differently than what's on file no longer causes
 * a duplicate Account. Added resolveExistingMember, which centralises the "does this guest
 * already have a member?" decision (active-portal-User path, then LPM-by-email/phone path)
 * that used to live as a flawed accountWithBanyanMembership gate inside
 * MemberPortalRegistrationHandler.getOrEnrollMember. Removed the now-unused
 * getExistingLoyaltyProgramMember dispatcher (superseded by resolveExistingMember) — it had
 * no other callers.
 *
 * 2026-08-07: DigitalAlchemy
 * getOrCreateAccount now calls AccountSelector.selectPersonAccountsByEmails(emails, true) —
 * the full-field-set overload — instead of the narrow default. The narrow query only ever
 * carried email/membership fields; EnrollmentUtils.createNewAccountRecord clones whatever
 * Account this method returns and silently drops any field not queried (phone, address, stay
 * history, etc. — the same failure mode VisaCardholderBatch hit and fixed on 2026-07-13 for
 * its own narrow-row usage). This is a single-lookup call site (never bulk), so the full field
 * set costs nothing meaningful here.
 *
 * 2026-08-12: DigitalAlchemy
 * Added ensureInternalAccountOwner. Confirmed live in PROD (5 real guests, 1,236 Accounts
 * org-wide) that an Account's Owner can drift to a portal-type user (e.g. a property front
 * office / F&B service login) — when that happens, Salesforce's own post-return User insert
 * inside Auth.HeadlessSelfRegistrationHandler (outside anything this class's caller can
 * try/catch) fails with OP_WITH_INVALID_USER_TYPE_EXCEPTION, since a portal-owned Account can
 * never host another portal User. Called from MemberPortalRegistrationHandler.createUser right
 * before the User is built, for both the existing-member and newly-enrolled-member paths.
 *
 * 2026-08-12: DigitalAlchemy
 * ensureInternalAccountOwner's fallback-owner lookup corrected: switched from
 * UserSelector.selectUserByProfiles (Profile.Name only, no ORDER BY) to the new
 * selectActiveUserByProfileAndName. Caught live in bg-full: this org has more than one active
 * User on the 'Integration User' profile ('Integration User WMP' among them), so the
 * Profile-only lookup could non-deterministically land on the wrong one — confirmed by a live
 * smoke test, which landed on 'Integration User WMP' rather than the intended general-purpose
 * 'Integration User'. The new lookup filters on both Profile.Name and Name to pin the exact
 * intended fallback owner.
 *
 * 2026-08-12: DigitalAlchemy
 * ensureInternalAccountOwner no longer hardcodes the fallback owner's Name in Apex
 * (AccountConstants.INTERNAL_FALLBACK_OWNER_PROFILE, now removed) — reads it instead from
 * System_Parameter__mdt.Default.Registration_Fallback_Owner__c, so BG can update it
 * declaratively (no code deploy) if that User is ever renamed or replaced. Also switched from a
 * silent no-op to throwing AccountUtils.CustomException when the configured owner is blank or
 * unresolvable, so a future config drift gets logged via logRegistrationError instead of
 * silently regressing back to the original bug with no trace anywhere.
 *
 * 2026-08-13: DigitalAlchemy
 * ensureInternalAccountOwner also guards against a Standard-owned Account whose Owner has no
 * Role — Weber found, and a live portal User insert attempt confirmed, that Salesforce rejects
 * portal User creation with "portal account owner must have a role" independently of Owner.
 * UserType. This explains 2 of the 3 previously-unresolved registration failures
 * (andrea.witono@gmail.com, fernando.capollo@gmail.com — both owned by a Standard user with no
 * Role). The guard now reassigns to the fallback owner whenever the current owner is either not
 * Standard OR has no Role — the fallback owner itself is verified to be both Standard and
 * role-assigned.
 *
 * 2026-10-16: DigitalAlchemy
 * getOrCreateAccount is back to the pre-2026-07-27 exact FirstName + LastName + Email match
 * (AccountSelector.selectPersonAccountByFullNameAndEmail). The email-only match enrolled the
 * newest Account sharing the email, so when family members or travel companions share one
 * email the guest was enrolled on a relative's Account and inherited that person's name and
 * stays. The duplicate-member requirement only ever covered member matching, which stays
 * email/phone-based in resolveExistingMember and is unchanged.
 */
public without sharing class RegistrationAccountService {

    private static final String MEMBER_STATUS_ACTIVE = 'Active';

    /**
     * @description Gets an existing person account or creates a new one, matched on exact
     * FirstName + LastName + Email. Used solely as the fallback source of an Account to enroll
     * when resolveExistingMember finds no existing LoyaltyProgramMember — member resolution
     * itself does not depend on this list.
     * @param userData Auth.UserData containing user information
     * @return List<Account> Every existing Account matching the typed name and email, or a single freshly-built one.
     */
    public List<Account> getOrCreateAccount(Auth.UserData userData) {
        //Modified by DigitalAlchemy on 2026/10/16 -- back to exact name + email. Matching on email
        //alone picked whichever Account sharing the email was newest, which for a shared family or
        //booker email is often a different person. With the name required, another person's
        //Account is never the clone source; if nothing matches, a fresh Account is built from
        //the registration details instead. The blank-email guard stays so a null email can never
        //match Accounts that simply have no email on file.
        List<Account> existingAccounts = String.isNotBlank(userData.email)
            ? AccountSelector.selectPersonAccountByFullNameAndEmail(
                userData.firstName, userData.lastName, userData.email, false
              )
            : new List<Account>();

        if (!existingAccounts.isEmpty()) {
            return existingAccounts;
        }

        // No existing account found, create new one
        return new List<Account>{createNewAccount(userData)};
    }

    /**
     * @description Creates a new person account from Auth.UserData
     * @param userData Auth.UserData containing user information
     * @return Account The newly created account (not yet inserted)
     */
    @TestVisible
    private Account createNewAccount(Auth.UserData userData) {
        String phoneNumber = extractPhoneNumber(userData);

        Account newAccount = new Account(
            FirstName = userData.firstName,
            LastName = userData.lastName,
            PersonEmail = userData.email,
            PersonMobilePhone = phoneNumber,
            RecordTypeId = Schema.SObjectType.Account
                .getRecordTypeInfosByDeveloperName()
                .get('PersonAccount')
                .getRecordTypeId(),
            Number_of_Stays__c = 0,
            Stay_Count__c = 0,
            Spend_Amount__c = 0,
            Description = ''
        );

        return newAccount;
    }

    /**
     * @description Extracts phone number from Auth.UserData attribute map
     * @param userData Auth.UserData containing user information
     * @return String The phone number or empty string if not found
     */
    @TestVisible
    private String extractPhoneNumber(Auth.UserData userData) {
        if (userData.attributeMap.containsKey('phone') &&
            userData.attributeMap.get('phone') != null) {
            return userData.attributeMap.get('phone');
        }
        return '';
    }

    /**
     * @description Resolves whether this guest already has a LoyaltyProgramMember, matching by
     * email or phone (Weber-approved design):
     * Branch A — an existing ACTIVE portal User matches by email or phone: if their linked LPM
     * is Active, throws (the guest already has a full account — they should log in instead);
     * if Pending Activation (or any other non-Active status), the member is returned so the
     * caller can cascade the freshly-typed name onto the Account and flip status to Active.
     * Branch B — no active-User match: look up the LPM directly by email or phone (newest
     * record first, per LoyaltyMembershipSelector's ORDER BY CreatedDate DESC). Active is
     * returned as-is (name never overwritten); Pending Activation is returned for the caller
     * to cascade, same as Branch A. No match at all returns null — caller enrolls a new member.
     * When the email match and phone match resolve to different records, email wins and the
     * losing record's PersonMobilePhone is cleared so that phone number can't stay ambiguously
     * attached to two identities.
     * @param loyaltyMemberId explicit LPM Id from the OAuth attribute map, if present — takes priority over everything else
     * @param email guest's email from the registration attempt
     * @param phone guest's phone from the registration attempt, may be blank
     * @return the matched LoyaltyProgramMember, or null if none exists
     * @throws RegistrationDataValidator.RegistrationValidationException if an Active member already has an active portal login
     */
    public LoyaltyProgramMember resolveExistingMember(String loyaltyMemberId, String email, String phone) {
        if (String.isNotBlank(loyaltyMemberId)) {
            return getExistingMemberByMemberId(loyaltyMemberId);
        }

        // ─── Branch A: existing ACTIVE portal User, by email or phone ─────────
        List<User> activeUsersByEmail = String.isNotBlank(email)
            ? UserSelector.selectMemberPortalGuestByEmail(new Set<String>{ email })
            : new List<User>();
        List<User> activeUsersByPhone = String.isNotBlank(phone)
            ? UserSelector.selectMemberPortalGuestByMobilePhone(new Set<String>{ phone })
            : new List<User>();

        Id activeUserAccountId = !activeUsersByEmail.isEmpty()
            ? activeUsersByEmail[0].AccountId
            : (!activeUsersByPhone.isEmpty() ? activeUsersByPhone[0].AccountId : null);

        if (!activeUsersByEmail.isEmpty() && !activeUsersByPhone.isEmpty()
                && activeUsersByEmail[0].AccountId != activeUsersByPhone[0].AccountId) {
            clearConflictingPhone(activeUsersByPhone[0].AccountId);
        }

        if (activeUserAccountId != null) {
            LoyaltyProgramMember memberForActiveUser =
                getExistingMemberByMemberAccount(new Set<Id>{ activeUserAccountId });
            if (memberForActiveUser != null) {
                if (memberForActiveUser.MemberStatus == MEMBER_STATUS_ACTIVE) {
                    throw new RegistrationDataValidator.RegistrationValidationException(
                        'Existing withBanyan Member ID: ' + memberForActiveUser.MembershipNumber
                    );
                }
                return memberForActiveUser; // Pending Activation (or other) — caller cascades.
            }
            // Active login exists but no linked LPM at all — fall through to Branch B.
        }

        // ─── Branch B: LoyaltyProgramMember directly by email or phone ────────
        List<LoyaltyProgramMember> membersByEmail = String.isNotBlank(email)
            ? LoyaltyMembershipSelector.selectMemberByEmail(email)
            : new List<LoyaltyProgramMember>();
        List<LoyaltyProgramMember> membersByPhone = String.isNotBlank(phone)
            ? LoyaltyMembershipSelector.selectMemberByPhone(phone)
            : new List<LoyaltyProgramMember>();

        if (!membersByEmail.isEmpty()) {
            if (!membersByPhone.isEmpty()
                    && membersByPhone[0].Contact.AccountId != membersByEmail[0].Contact.AccountId) {
                clearConflictingPhone(membersByPhone[0].Contact.AccountId);
            }
            return membersByEmail[0];
        }
        if (!membersByPhone.isEmpty()) {
            return membersByPhone[0];
        }
        return null;
    }

    /**
     * @description Guards against an Account that the platform's own subsequent User insert
     * would reject, before that insert runs (see class-level 2026-08-12/13 history notes). Two
     * independent platform constraints are checked — the Account must be owned by an internal
     * (Standard) user, AND that owner must have a Role assigned; either gap alone is enough to
     * fail the insert, with a different platform error for each ("OP_WITH_INVALID_USER_TYPE_
     * EXCEPTION" vs "portal account owner must have a role"). No-op when the Account is already
     * correctly owned or when no Account is found for the Contact. Throws — rather than silently
     * returning — when the configured fallback owner (System_Parameter__mdt.Default.
     * Registration_Fallback_Owner__c) is blank or doesn't resolve to an active User: a silent
     * no-op here would leave the guest to fail at the platform's post-return User insert exactly
     * as before this fix existed, with no trace in any logging this codebase controls (that
     * failure happens outside any try/catch — see class header). Throwing here, inside
     * MemberPortalRegistrationHandler.createUser's try/catch, means a config gap (e.g. the
     * fallback owner User was renamed, deactivated, or lost its Role) gets logged via
     * logRegistrationError instead of failing invisibly.
     * @param contactId Contact behind the member being activated/enrolled; no-op if null
     * @throws AccountUtils.CustomException if the configured fallback owner is missing or unresolvable
     */
    public void ensureInternalAccountOwner(Id contactId) {
        if (contactId == null) return;

        Account account = AccountSelector.selectAccountByContactId(contactId);
        if (account == null || account.OwnerId == null) return;

        //Modified by DigitalAlchemy on 2026/09/05 -- the UserType/UserRoleId pair moved into
        //AccountOwnerService.isPortalCapableOwner, which adds the IsActive leg this check was missing.
        //Without it a deactivated owner that still held a Role passed as valid here and then
        //failed downstream with INACTIVE_OWNER_OR_USER; the deactivated owner behind the VISA
        //batch failure was caught only because it happened to have no Role at all.
        if (AccountOwnerService.isPortalCapableOwner(account.Owner)) return;

        DatabaseUtils.updateSObjects(
            new List<SObject>{ new Account(Id = account.Id, OwnerId = AccountOwnerService.getFallbackOwnerId()) }, true
        );
    }

    // Clears PersonMobilePhone on an Account whose phone match lost to a different email
    // match (Weber-approved: prevents one phone number staying ambiguously attached to two
    // identities, which could otherwise cause a wrong match on a future registration attempt).
    private void clearConflictingPhone(Id losingAccountId) {
        if (losingAccountId == null) return;
        DatabaseUtils.updateSObjects(
            new List<SObject>{ new Account(Id = losingAccountId, PersonMobilePhone = null) }, true
        );
    }

    public LoyaltyProgramMember getExistingMemberByMemberId(String loyaltyMemberId) {
        List<LoyaltyProgramMember> members =
            LoyaltyMembershipSelector.selectMemberByMemberId(loyaltyMemberId);

        if (!members.isEmpty()) {
            return members.get(0);
        }

        return null;
    }

    public LoyaltyProgramMember getExistingMemberByMemberEmail(String email) {
        List<LoyaltyProgramMember> members =
            LoyaltyMembershipSelector.selectMemberByEmail(email);

        if (!members.isEmpty()) {
            return members.get(0);
        }

        return null;
    }

    public LoyaltyProgramMember getExistingMemberByMemberPhone(String phone) {
        List<LoyaltyProgramMember> members =
            LoyaltyMembershipSelector.selectMemberByPhone(phone);

        if (!members.isEmpty()) {
            return members.get(0);
        }

        return null;
    }

    public LoyaltyProgramMember getExistingMemberByMemberAccount(Set<Id> accountIdSet) {
        List<LoyaltyProgramMember> members =
            LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(accountIdSet);

        if (!members.isEmpty()) {
            return members.get(0);
        }

        return null;
    }
}
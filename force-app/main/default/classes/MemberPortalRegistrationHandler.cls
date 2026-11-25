/**
 * @description Refactored implementation of headless self-registration handler for Member Portal
 * This class replaces AutocreatedHeadlessSelfReg1753122749673 with a clean, maintainable architecture
 * following SOLID principles and proper separation of concerns.
 * 
 * @author DigitalAlchemy
 * @see AutocreatedHeadlessSelfReg1753122749673 (original implementation kept for reference)
 *
 * History:
 * 2026-06-30: DigitalAlchemy
 * Applied compound withBanyanMembership__pc + __pr null check; fixed NPE on member?.ContactId.
 *
 * 2026-07-27: DigitalAlchemy
 * Duplicate-member fix (Weber-approved design — see
 * docs/td/enrollment-member-portal-technical-design.md): getOrEnrollMember no longer computes
 * accountWithBanyanMembership (required an exact FirstName+LastName+Email match and silently
 * missed real members on any name mismatch). Matching moved to
 * RegistrationAccountService.resolveExistingMember (email/phone, active-portal-User-aware,
 * status-aware). New cascadeNameAndActivate finalises a Pending Activation member's name from
 * the freshly-typed registration data at the moment of activation; an Active member's name is
 * never touched.
 *
 * 2026-07-31: DigitalAlchemy
 * updateMemberTierExpiration: added a guard to skip the overwrite when the member's current
 * tier carries the VISA status-match ReasonForChange (LoyaltyMemberTierConstants.
 * REASON_VIPA_STATUS_MATCH) — otherwise this method silently clobbered the +1-year date
 * already set by LoyaltyMemberTierTriggerHandler.stampVisaStatusMatchTierExpiration. Also
 * switched the raw DML to DatabaseUtils.updateSObjects per house convention.
 *
 * 2026-08-10: DigitalAlchemy
 * logRegistrationError now publishes via IntegrationLogService.publishAsEvent instead of
 * inserting IntegrationLog__c directly — createUser is a platform entry point, and when it
 * re-throws (which it always does on failure), the whole transaction rolls back, taking the
 * error log with it. Confirmed empirically: PROD had zero IntegrationLog__c rows with
 * HTTPStatusCode__c = 'Error' for this function, ever. publishAsEvent routes the write through
 * ApplicationLogEvent__e (Publish Immediately) so it survives the rollback. logRegistrationAttempt
 * (the unconditional 'Success' log) is unchanged — it was never affected, since no exception is
 * involved on that path.
 *
 * 2026-08-12: DigitalAlchemy
 * createUser now calls accountService.ensureInternalAccountOwner(member?.ContactId) before
 * building the User (new Step 5). Confirmed live in PROD: several guests' Accounts had drifted
 * to being owned by a portal-type user (property front office / F&B service logins), which
 * makes Salesforce's own post-return User insert — outside this method's try/catch entirely —
 * fail with OP_WITH_INVALID_USER_TYPE_EXCEPTION. See RegistrationAccountService's class header
 * for the full mechanism.
 *
 * 2026-08-12: DigitalAlchemy
 * Regression fix: this branch was built from a point before the 2026-07-31 VISA
 * status-match TierExpirationDate guard existed (see
 * docs/rca/visa-tier-expiration-status-match-overwrite-rca.md), so this branch's Quick
 * Deploy for the portal-owned-Account fix (above) silently overwrote that guard in PROD —
 * updateMemberTierExpiration went back to unconditionally re-dating every tier, including
 * VISA status-matched ones. Re-added here. Caught same-day via a DEV/PROD alignment check,
 * before a second live incident could occur.
 *
 * 2026-08-24: DigitalAlchemy
 * getOrEnrollMember now passes isMemberPortalChannel = true explicitly to
 * EnrollmentUtils.processMemberEnrollment. The 2026-08-14 EnrollmentUtils fix for unresolved
 * RegisterProperty__c codes only engaged when enrollmentSource matched the literal string
 * 'Member Portal' — but this handler's registerSource comes from the guest-typed
 * RegisterSource__c attribute, and the login page actually sends 'email' for ordinary
 * registrations. Confirmed live in PROD (IntegrationLog__c, POST-Enrollment-MemberPortal,
 * RegisterProperty__c = 'CRO') still throwing INVALID_FIELD after that fix shipped. This channel
 * is always Member Portal regardless of what the guest-typed source label says, so the flag is
 * passed as a literal rather than derived from registerSource.
 *
 */
global class MemberPortalRegistrationHandler implements Auth.HeadlessSelfRegistrationHandler {
    
    // Service dependencies (can be mocked for testing)
    @TestVisible
    private RegistrationDataValidator validator;
    @TestVisible
    private RegistrationAccountService accountService;
    @TestVisible
    private RegistrationUserFactory userFactory;
    
    /**
     * @description Constructor initializes service dependencies
     */
    public MemberPortalRegistrationHandler() {
        this.validator = new RegistrationDataValidator();
        this.accountService = new RegistrationAccountService();
        this.userFactory = new RegistrationUserFactory();
    }
    
    /**
     * @description Creates a new user for headless self-registration
     * @param profileId The profile Id to assign to the user
     * @param userData Auth.UserData containing user information from OAuth provider
     * @param customUserDataMap Custom user data (not used in current implementation)
     * @param experienceId The Experience Cloud site Id
     * @param password The password (if using password-based auth)
     * @return User The created user record
     * @throws RegistrationDataValidator.RegistrationValidationException if validation fails
     */
    global User createUser(
        Id profileId, 
        Auth.UserData userData, 
        String customUserDataMap, 
        String experienceId, 
        String password
    ) {
        // Log incoming registration request
        logRegistrationAttempt(userData);
        
        try {
            // Step 1: Validate email and check preconditions
            validator.validateRegistrationData(
                userData.email,
                userData.firstName,
                userData.lastName
            );
            
            // Step 2: Get or create account
            // Account account = accountService.getOrCreateAccount(userData);
            List<Account> accountList = accountService.getOrCreateAccount(userData);
            
            // Step 3: Check for existing loyalty member or enroll new one
            LoyaltyProgramMember member = getOrEnrollMember(
                accountList,
                userData,
                userFactory.extractRegisterSource(userData),
                userFactory.extractRegisterProperty(userData)
            );
            
            // Step 4: Update tier expiration if needed
            if(member != null){
                updateMemberTierExpiration(member.Id);
            }
            // Step 5: Guard against a portal-owned Account before the platform's own post-return
            // User insert runs (2026-08-12 — see RegistrationAccountService class header).
            accountService.ensureInternalAccountOwner(member?.ContactId);

            // Step 6: Build and return User record
            User newUser = userFactory.buildUser(profileId, userData, member?.ContactId);
            
            return newUser;
            
        } catch (RegistrationDataValidator.RegistrationValidationException ex) {
            logRegistrationError(userData, ex);
            // Re-throw to prevent user creation with invalid data
            throw ex;
        } catch (Exception ex) {
            logRegistrationError(userData, ex);
            // Re-throw unexpected errors
            throw ex; 
        }
    }
    
    /**
     * @description Gets existing member or enrolls new member. Duplicate-member fix
     * (2026-07-27, Weber-approved — see docs/td/enrollment-member-portal-technical-design.md):
     * matching now happens entirely in RegistrationAccountService.resolveExistingMember
     * (email/phone, active-portal-User-aware, status-aware), replacing the old
     * accountWithBanyanMembership flag that required an exact FirstName+LastName+Email match
     * on accountList and silently missed real members on any name mismatch. accountList is now
     * only consulted as the enrollment source when no existing member is found.
     * @param accountList Account(s) matched by email, or a single freshly-built one — see RegistrationAccountService.getOrCreateAccount
     * @param userData Auth.UserData containing user information
     * @param registerSource The registration source
     * @param registerProperty The registration property
     * @return LoyaltyProgramMember The member record (existing or newly created)
     */
    @TestVisible
    private LoyaltyProgramMember getOrEnrollMember(
        List<Account> accountList,
        Auth.UserData userData,
        String registerSource,
        String registerProperty
    ) {
        if (accountList.isEmpty()) {
            throw new AccountUtils.CustomException('Failed to create or find account for registration.');
        }

        String loyaltyMemberId = userData.attributeMap.containsKey('loyaltyProgramMember')
            ? userData.attributeMap.get('loyaltyProgramMember')
            : null;
        String phone = userData.attributeMap.containsKey('phone')
            ? userData.attributeMap.get('phone')
            : null;

        LoyaltyProgramMember existingMember =
            accountService.resolveExistingMember(loyaltyMemberId, userData.email, phone);

        if (existingMember != null) {
            if (existingMember.MemberStatus == 'Pending Activation') {
                cascadeNameAndActivate(existingMember, userData);
            }
            return existingMember;
        }

        // No existing member, enroll new one. isMemberPortalChannel is passed as a literal true —
        // this call always originates from the Member Portal channel regardless of what value the
        // guest-typed registerSource carries (2026-08-24, see class header).
        LoyaltyProgramMember newMember = EnrollmentUtils.processMemberEnrollment(
            accountList[0],
            registerSource,
            registerProperty,
            null,
            true
        );

        // Reload member with all fields
        return LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(newMember.Id);
    }

    /**
     * @description Finalises a Pending Activation member at the moment the guest actually
     * creates their portal login: the freshly-typed name is authoritative and gets written
     * onto the Account (LoyaltyProgramMember has no name fields of its own), and the member
     * flips to Active. Does nothing to an Active (or any other status) member — that name
     * stays authoritative and is never touched here.
     * @param existingMember The Pending Activation member to activate
     * @param userData Auth.UserData containing the freshly-typed name
     */
    @TestVisible
    private void cascadeNameAndActivate(LoyaltyProgramMember existingMember, Auth.UserData userData) {
        existingMember.MemberStatus = 'Active';
        DatabaseUtils.updateSObjects(new List<SObject>{ existingMember }, true);

        if (existingMember.Contact != null && existingMember.Contact.AccountId != null) {
            Account accountToUpdate = new Account(
                Id = existingMember.Contact.AccountId,
                FirstName = userData.firstName,
                LastName = userData.lastName
            );
            DatabaseUtils.updateSObjects(new List<SObject>{ accountToUpdate }, true);
        }
    }
    
    /**
     * @description Updates member tier expiration to end of current year, unless the tier
     * is VISA status-matched (that tier already carries its own +1-year expiration and must
     * not be re-dated here).
     * @param memberId The loyalty program member Id
     */
    @TestVisible
    private void updateMemberTierExpiration(Id memberId) {
        List<LoyaltyMemberTier> tiers = [
            SELECT Id, TierExpirationDate, ReasonForChange
            FROM LoyaltyMemberTier
            WHERE LoyaltyMemberId = :memberId
            LIMIT 1
        ];

        if (!tiers.isEmpty()) {
            LoyaltyMemberTier currentTier = tiers[0];
            Boolean isVisaStatusMatch = currentTier.ReasonForChange != null
                && currentTier.ReasonForChange.contains(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH);
            if (isVisaStatusMatch) {
                return;
            }
            Date endOfYear = Date.newInstance(System.today().year() + 1, 1, 1).addDays(-1);
            currentTier.TierExpirationDate = endOfYear;
            DatabaseUtils.updateSObjects(new List<SObject>{ currentTier }, true);
        }
    }
    
    /**
     * @description Logs registration attempt for audit trail
     * @param userData Auth.UserData containing user information
     */
    @TestVisible
    private void logRegistrationAttempt(Auth.UserData userData) {
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
            .functionName('POST-Enrollment-MemberPortal')
            .direction('Inbound')
            .statusCode('Success')
            .requestBody(JSON.serialize(userData))
            .responseBody('')
            .errorMessage('')
            .errorStackTrace('')
            .build();
        insert log;
    }
    
    /**
     * @description Logs registration error for troubleshooting
     * @param userData Auth.UserData containing user information
     * @param ex The exception that occurred
     */
    @TestVisible
    private void logRegistrationError(Auth.UserData userData, Exception ex) {
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
            .functionName('POST-Enrollment-MemberPortal')
            .direction('Inbound')
            .statusCode('Error')
            .requestBody(JSON.serialize(userData))
            .responseBody('')
            .errorMessage(ex.getMessage())
            .errorStackTrace(ex.getStackTraceString())
            .build();
        IntegrationLogService.publishAsEvent(log);
    }
}
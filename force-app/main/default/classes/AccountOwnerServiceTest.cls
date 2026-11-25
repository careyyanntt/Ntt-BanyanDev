/**
 * Tests for AccountOwnerService — the shared owner-validity resolution used by the enrollment
 * clone path and the member portal registration guard.
 *
 * An inactive owner cannot be produced by inserting an Account and reassigning it (Salesforce
 * rejects exactly that, which is the bug under test), so the unusable-owner scenarios are driven
 * through a mocked UserSelector rather than real DML. The fallback-resolution scenarios are
 * likewise mocked rather than reading the org's real configured owner: the lookup matches on
 * Profile.Name AND Name, and the 'Integration User' User sits on the 'Integration User' profile
 * in PROD but on 'System Administrator' in bg-partial, so a test depending on live org data
 * would pass in PROD and fail in the sandbox.
 *
 * History:
 * 2026-09-05: DigitalAlchemy
 * Initial version.
 *
 */
@isTest
private class AccountOwnerServiceTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    // Resets the transaction-scoped caches so each test starts from a clean lookup.
    private static void clearCaches() {
        AccountOwnerService.activeOwnerCache = new Map<Id, Boolean>();
        AccountOwnerService.cachedFallbackOwnerId = null;
    }

    // 15-character User Ids. Deliberately not 18-character: those carry a checksum suffix that
    // Id.valueOf validates, so a hand-built 18-char literal throws System.StringException.
    private static Id fakeUserId(Integer seed) {
        return Id.valueOf('005' + String.valueOf(100000000000L + seed));
    }

    // User.UserType is not writeable in Apex, so an in-memory owner stub has to be deserialized
    // rather than constructed. These never touch the database — they stand in for rows the
    // selector would have returned.
    private static User stubOwner(Id userId, Boolean isActive, String userType, Id userRoleId) {
        Map<String, Object> fields = new Map<String, Object>{
            'IsActive'   => isActive,
            'UserType'   => userType,
            'UserRoleId' => userRoleId
        };
        if (userId != null) fields.put('Id', userId);
        return (User) JSON.deserialize(JSON.serialize(fields), User.class);
    }

    // ─── isPortalCapableOwner ────────────────────────────────────────────────

    @isTest static void testIsPortalCapableOwner_ActiveInternalWithRole_True() {
        Assert.isTrue(AccountOwnerService.isPortalCapableOwner(stubOwner(null, true, 'Standard', fakeUserId(1))),
            'An active Standard User holding a Role must be portal-capable');
    }

    @isTest static void testIsPortalCapableOwner_Inactive_False() {
        // The gap this fix closes: deactivated, but Standard and holding a Role, so the pre-fix
        // UserType+UserRoleId check would have passed it straight through.
        Assert.isFalse(AccountOwnerService.isPortalCapableOwner(stubOwner(null, false, 'Standard', fakeUserId(2))),
            'A deactivated owner must fail the portal check even when it holds a Role');
    }

    @isTest static void testIsPortalCapableOwner_PortalUserType_False() {
        Assert.isFalse(AccountOwnerService.isPortalCapableOwner(stubOwner(null, true, 'PowerCustomerSuccess', fakeUserId(3))),
            'A portal-type owner must fail the portal check');
    }

    @isTest static void testIsPortalCapableOwner_NoRole_False() {
        Assert.isFalse(AccountOwnerService.isPortalCapableOwner(stubOwner(null, true, 'Standard', null)),
            'An owner with no Role must fail the portal check');
    }

    @isTest static void testIsPortalCapableOwner_NullUser_False() {
        Assert.isFalse(AccountOwnerService.isPortalCapableOwner(null), 'A null owner must fail the portal check');
    }

    // ─── isActiveOwner ───────────────────────────────────────────────────────

    @isTest static void testIsActiveOwner_NullId_False() {
        clearCaches();
        Assert.isFalse(AccountOwnerService.isActiveOwner(null), 'A null owner Id must be treated as inactive');
    }

    @isTest static void testIsActiveOwner_InactiveOwner_False() {
        clearCaches();
        Id ownerId = fakeUserId(4);
        UserSelector.setInstance(new MockUserSelector(new List<User>{ stubOwner(ownerId, false, 'Standard', fakeUserId(5)) }));
        Assert.isFalse(AccountOwnerService.isActiveOwner(ownerId), 'A deactivated owner must be reported inactive');
    }

    @isTest static void testIsActiveOwner_ActiveOwnerWithoutRole_True() {
        // Deliberately role-less: the clone path only needs the owner to be active, so an active
        // owner lacking a Role must NOT be treated as unusable here.
        clearCaches();
        Id ownerId = fakeUserId(13);
        UserSelector.setInstance(new MockUserSelector(new List<User>{ stubOwner(ownerId, true, 'Standard', null) }));
        Assert.isTrue(AccountOwnerService.isActiveOwner(ownerId), 'An active owner must pass the DML-ownership check even with no Role');
    }

    @isTest static void testIsActiveOwner_UnknownOwner_False() {
        clearCaches();
        UserSelector.setInstance(new MockUserSelector(new List<User>()));
        Assert.isFalse(AccountOwnerService.isActiveOwner(fakeUserId(6)), 'An owner Id resolving to no User must be treated as inactive');
    }

    @isTest static void testIsActiveOwner_CachesResult() {
        clearCaches();
        Id ownerId = fakeUserId(7);
        MockUserSelector mock = new MockUserSelector(new List<User>{ stubOwner(ownerId, false, 'Standard', fakeUserId(8)) });
        UserSelector.setInstance(mock);

        AccountOwnerService.isActiveOwner(ownerId);
        AccountOwnerService.isActiveOwner(ownerId);
        AccountOwnerService.isActiveOwner(ownerId);

        Assert.areEqual(1, mock.ownerEligibilityCallCount,
            'Repeated resolution of the same owner must hit the selector once, since a batch chunk resolves the same owner per record');
    }

    // ─── getFallbackOwnerId ──────────────────────────────────────────────────

    @isTest static void testGetFallbackOwnerId_ResolvesConfiguredUser() {
        clearCaches();
        Id fallbackId = fakeUserId(18);
        UserSelector.setInstance(new MockUserSelector(
            new List<User>(),
            new List<User>{ stubOwner(fallbackId, true, 'Standard', fakeUserId(19)) }
        ));
        Assert.areEqual(fallbackId, AccountOwnerService.getFallbackOwnerId(),
            'getFallbackOwnerId must resolve the User matching the configured fallback owner name');
    }

    @isTest static void testGetFallbackOwnerId_UnresolvableFallback_Throws() {
        clearCaches();
        // Fallback owner configured but no matching active User — the config-gap case the service
        // throws on rather than silently assigning ownership somewhere unintended.
        UserSelector.setInstance(new MockUserSelector(new List<User>(), new List<User>()));

        Boolean threw = false;
        try {
            AccountOwnerService.getFallbackOwnerId();
        } catch (AccountUtils.CustomException ex) {
            threw = true;
            Assert.isTrue(ex.getMessage().contains('fallback owner'),
                'The thrown message must name the fallback owner so the config gap is actionable from the log');
        }
        Assert.isTrue(threw, 'An unresolvable fallback owner must throw rather than silently no-op');
    }

    @isTest static void testGetFallbackOwnerId_CachesResult() {
        clearCaches();
        MockUserSelector mock = new MockUserSelector(
            new List<User>(),
            new List<User>{ stubOwner(fakeUserId(20), true, 'Standard', fakeUserId(21)) }
        );
        UserSelector.setInstance(mock);

        AccountOwnerService.getFallbackOwnerId();
        AccountOwnerService.getFallbackOwnerId();

        Assert.areEqual(1, mock.fallbackCallCount, 'The fallback owner must be resolved once per transaction');
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Stub IUserSelector returning canned rows, so the unusable-owner scenarios can be exercised
     * without DML the platform would reject. Counts calls so the caching behaviour is assertable.
     */
    private class MockUserSelector implements UserSelector.IUserSelector {
        private List<User> ownerEligibilityRows;
        private List<User> fallbackRows;
        public Integer ownerEligibilityCallCount = 0;
        public Integer fallbackCallCount = 0;

        public MockUserSelector(List<User> ownerEligibilityRows) {
            this(ownerEligibilityRows, new List<User>());
        }
        public MockUserSelector(List<User> ownerEligibilityRows, List<User> fallbackRows) {
            this.ownerEligibilityRows = ownerEligibilityRows;
            this.fallbackRows = fallbackRows;
        }

        public List<User> selectOwnerEligibilityByIds(Set<Id> userIds) {
            this.ownerEligibilityCallCount++;
            return this.ownerEligibilityRows;
        }
        public List<User> selectActiveUserByProfileAndName(String profileName, String userName) {
            this.fallbackCallCount++;
            return this.fallbackRows;
        }
        public User selectUserInfoById(Id userId) { return new User(); }
        public List<User> selectUserInfoByIds(Set<Id> userIds) { return new List<User>(); }
        public List<User> selectUserByProfiles(Set<String> profiles) { return new List<User>(); }
        public List<User> selectUserByEmail(Set<String> emails) { return new List<User>(); }
        public List<User> selectMemberPortalGuestByEmail(Set<String> emails) { return new List<User>(); }
        public List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones) { return new List<User>(); }
    }
}
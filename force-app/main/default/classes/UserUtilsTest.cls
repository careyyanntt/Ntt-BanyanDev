/**
 * Description:
 * Apex test class for UserUtils. Verifies behavior of memberEmailDupeCheck(String).
 *
 * Tests included:
 * - testMemberEmailDupeCheck_nullOrBlank(): confirms method returns an empty list for null or blank input.
 * - testMemberEmailDupeCheck_noMatch(): confirms method returns an empty list when no matching users exist.
 * - testMemberEmailDupeCheck_withMatch(): injects a test double for UserSelector to ensure the method
 *     returns matching users and correctly trims input before lookup.
 *
 * Notes:
 * - This test class uses a TestUserSelector inner class to avoid depending on org-specific Profile names
 *   (e.g., 'MemberPortalGuest') and to keep tests isolated.
 * - Each test follows best practices for unit tests: clear arrange-act-assert structure and no reliance
 *   on existing org data.
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-04-25: Created test class for UserUtils
 */
@IsTest
private class UserUtilsTest {
    @IsTest static void testMemberEmailDupeCheck_nullOrBlank() {
        // null input
        List<User> resultNull = UserUtils.memberEmailDupeCheck(null);
        System.assertNotEquals(null, resultNull, 'Result should not be null for null input');
        System.assertEquals(0, resultNull.size(), 'Expected empty list for null input');

        // blank input
        List<User> resultBlank = UserUtils.memberEmailDupeCheck('   ');
        System.assertNotEquals(null, resultBlank, 'Result should not be null for blank input');
        System.assertEquals(0, resultBlank.size(), 'Expected empty list for blank input');
    }

    @IsTest static void testMemberEmailDupeCheck_noMatch() {
        // Ensure no user exists with this email
        String testEmail = 'no.match.' + Datetime.now().getTime() + '@example.com';
        List<User> result = UserUtils.memberEmailDupeCheck(testEmail);
        System.assertNotEquals(null, result, 'Result should not be null when no users found');
        System.assertEquals(0, result.size(), 'Expected empty list when no matching users exist');
    }

    @IsTest static void testMemberEmailDupeCheck_withMatch() {
        // Create a User with a known email.
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Alias = 'tuser',
            Email = 'test.user.' + Datetime.now().getTime() + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = 'test.user.' + Datetime.now().getTime() + '@example.com',
            ProfileId = p.Id
        );
        insert u;

        // Install a test IUserSelector that returns the inserted user for the email lookup.
        TestUserSelector testSelector = new TestUserSelector(u);
        UserSelector.setInstance(testSelector);

        // Call the util - it should trim and pass the email through to selector
        String emailWithSpaces = '  ' + u.Email + '  ';
        Test.startTest();
        List<User> matches = UserUtils.memberEmailDupeCheck(emailWithSpaces);
        Test.stopTest();

        System.assertNotEquals(null, matches, 'Matches should not be null when a user exists');
        System.assertEquals(1, matches.size(), 'Expected exactly one matching user from test selector');
        System.assertEquals(u.Id, matches[0].Id, 'Inserted user should be present in the returned matches');
    }

    // Test double for UserSelector.IUserSelector
    // Implements minimal behavior needed for the tests above. Returns the expected user when the
    // provided email or id matches the expectedUser; otherwise returns empty lists or nulls.
    private class TestUserSelector implements UserSelector.IUserSelector {
        private User expectedUser;
        TestUserSelector(User u) {
            this.expectedUser = u;
        }

        // Return the expected user when the Id matches
        public User selectUserInfoById(Id userId) {
            if(userId == expectedUser.Id) return expectedUser;
            return null;
        }

        // Return the expected user when the Id set contains it
        public List<User> selectUserInfoByIds(Set<Id> userIds) {
            if(userIds != null && userIds.contains(expectedUser.Id)) return new List<User>{expectedUser};
            return new List<User>();
        }

        // Not used in these tests; return empty list for safety
        public List<User> selectUserByProfiles(Set<String> profiles) {
            return new List<User>();
        }

        // Return the expected user when the email set contains it
        public List<User> selectUserByEmail(Set<String> emails) {
            if(emails != null && emails.contains(expectedUser.Email)) return new List<User>{expectedUser};
            return new List<User>();
        }

        // Selector used by UserUtils.memberEmailDupeCheck; return expected user when emails match
        public List<User> selectMemberPortalGuestByEmail(Set<String> emails) {
            if(emails != null && emails.contains(expectedUser.Email)) return new List<User>{expectedUser};
            return new List<User>();
        }
        public List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones) { return new List<User>(); }
        public List<User> selectActiveUserByProfileAndName(String profileName, String userName) { return new List<User>(); }
        public List<User> selectOwnerEligibilityByIds(Set<Id> userIds) { return new List<User>(); }
    }
}
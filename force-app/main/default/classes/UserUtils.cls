/**
 * Description:
 * A utility class for handling user-related operations.
 * This class includes methods for detecting duplicate emails for Users.
 *
 * Methods:
 * - memberEmailDupeCheck(String emailAddress): Returns true if a User already exists with the given email; false otherwise.
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-04-13: DigitalAlchemy
 *   Initial version.
 */
public with sharing class UserUtils {
    /**
     * Checks whether a User already exists with the provided email address
     * by leveraging UserSelector.selectUserByEmail(String) which returns a List<User>.
     * Returns true if a duplicate exists (one or more Users returned); false otherwise.
     * If the email is null/blank, returns false.
     *
     * @param emailAddress The email address to check.
     * @return true if duplicate email exists; false otherwise.
     */
    public static List<User> memberEmailDupeCheck(String emailAddress) {
        if (String.isBlank(emailAddress)) {
            return new List<User>();
        }
        String trimmedEmail = emailAddress.trim();
        List<User> matches = UserSelector.selectMemberPortalGuestByEmail(new Set<String>{trimmedEmail});
        return matches != null ? matches : new List<User>();
    }

    public static List<User> memberMobilePhoneDupeCheck(String mobilePhone) {
        if (String.isBlank(mobilePhone) || String.isBlank(mobilePhone.trim())) {
            return new List<User>();
        }
        String trimmedMobilePhone = mobilePhone.trim();
        List<User> matches = UserSelector.selectMemberPortalGuestByMobilePhone(new Set<String>{trimmedMobilePhone});
        return matches != null ? matches : new List<User>();
    }
}
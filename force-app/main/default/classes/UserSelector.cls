/**
 * Centralises all SOQL queries for the User object.
 *
 * This selector can be called by:
 * - RegistrationAccountService
 * - UserUtils
 * - ChartController
 *
 * @group UserManagement
 *
 * History:
 * 2026-09-05: DigitalAlchemy
 * Added selectOwnerEligibilityByIds — AccountOwnerService needs IsActive/UserType/UserRoleId for
 * an arbitrary owner Id, and deliberately without an IsActive filter so an inactive owner is
 * still returned and can be recognised as unusable rather than as missing.
 *
 * 2026-08-12: DigitalAlchemy
 * Added selectActiveUserByProfileAndName — RegistrationAccountService.ensureInternalAccountOwner
 * needs a specific fallback-owner User, not just any active User sharing a Profile (this org has
 * more than one active User on the 'Integration User' profile).
 *
 */
public without sharing class UserSelector {
    public interface IUserSelector {
        User       selectUserInfoById(Id userId);
        List<User> selectUserInfoByIds(Set<Id> userIds);
        List<User> selectUserByProfiles(Set<String> profiles);
        List<User> selectUserByEmail(Set<String> emails);
        List<User> selectMemberPortalGuestByEmail(Set<String> emails);
        List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones);
        List<User> selectActiveUserByProfileAndName(String profileName, String userName);
        List<User> selectOwnerEligibilityByIds(Set<Id> userIds);
    }
    @TestVisible 
    private static IUserSelector instance; 
    public static IUserSelector getInstance(){
        if(UserSelector.instance == null)  setInstance(new UserSelectorImpl());
        return UserSelector.instance;
    }
    public static void setInstance(IUserSelector thisInstance){
        UserSelector.instance = thisInstance;
    }
    public UserSelector() {}
    
    public static User selectUserInfoById(Id userId){
        return getInstance().selectUserInfoById(userId);
    }
    public static List<User> selectUserInfoByIds(Set<Id> userIds){
        return getInstance().selectUserInfoByIds(userIds);
    }
    public static List<User> selectUserByProfiles(Set<String> profiles){
        return getInstance().selectUserByProfiles(profiles);
    }
    public static List<User> selectUserByEmail(Set<String> emails){
        return getInstance().selectUserByEmail(emails);
    }
    public static List<User> selectMemberPortalGuestByEmail(Set<String> emails){
        return getInstance().selectMemberPortalGuestByEmail(emails);
    }
    public static List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones){
        return getInstance().selectMemberPortalGuestByMobilePhone(mobilePhones);
    }
    public static List<User> selectActiveUserByProfileAndName(String profileName, String userName){
        return getInstance().selectActiveUserByProfileAndName(profileName, userName);
    }
    public static List<User> selectOwnerEligibilityByIds(Set<Id> userIds){
        return getInstance().selectOwnerEligibilityByIds(userIds);
    }

    public class UserSelectorImpl implements IUserSelector{
        public User selectUserInfoById(Id userId){
            List<User> users = this.selectUserInfoByIds(new Set<Id>{userId});
            if(!users.isEmpty()) return users.get(0);
            return new User();
        }
        public List<User> selectUserInfoByIds(Set<Id> userIds){
            return [
                SELECT Id, isActive, Hotel_Id__c
                FROM User 
                WHERE Id IN: userIds
            ];
        }
        public List<User> selectUserByProfiles(Set<String> profiles){
            return [
                SELECT Id, isActive, Hotel_Id__c
                FROM User 
                WHERE Profile.Name IN: profiles AND isActive = true
            ];
        }

        public List<User> selectUserByEmail(Set<String> emails){
            return [
                SELECT Id, isActive, Hotel_Id__c
                FROM User 
                WHERE Email IN: emails AND isActive = true
            ];
        }

        public List<User> selectMemberPortalGuestByEmail(Set<String> emails){
            return [
                SELECT Id, IsActive, AccountId, Hotel_Id__c, Username
                FROM User 
                WHERE Email IN: emails AND IsActive = true AND Profile.Name = 'MemberPortalGuest'
            ];
        }

        public List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones){
            return [
                SELECT Id, IsActive, AccountId, Hotel_Id__c, Username
                FROM User
                WHERE MobilePhone IN: mobilePhones AND IsActive = true AND Profile.Name = 'MemberPortalGuest'
            ];
        }

        // Filters on both Profile.Name AND the User's own Name, not Profile alone — a Profile
        // can have more than one active User on it (e.g. 'Integration User' the profile also
        // hosts 'Integration User WMP', a WeChat-Mini-Program-scoped account), and picking
        // "whichever the SOQL happens to return first" from a Profile-only filter is not a safe
        // way to land on a specific, intended User.
        public List<User> selectActiveUserByProfileAndName(String profileName, String userName){
            return [
                SELECT Id, IsActive, Hotel_Id__c
                FROM User
                WHERE Profile.Name = :profileName AND Name = :userName AND IsActive = true
            ];
        }

        // Owner-eligibility fields for AccountOwnerService.isActiveOwner. Deliberately does NOT
        // filter on IsActive — the caller needs to know an owner is inactive, so filtering the
        // row out here would make a deactivated owner indistinguishable from a deleted one.
        public List<User> selectOwnerEligibilityByIds(Set<Id> userIds){
            if(userIds == null || userIds.isEmpty()) return new List<User>();
            return [
                SELECT Id, IsActive, UserType, UserRoleId
                FROM User
                WHERE Id IN :userIds
            ];
        }
    }
}
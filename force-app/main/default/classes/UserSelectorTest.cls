/**
 * Test class for UserSelector.
 *
 * History:
 * 2026-07-07: DigitalAlchemy
 * Added selectMemberPortalGuestByMobilePhone (real impl + mock) and constructor
 * tests to close the 85% coverage gap for the PROD deploy.
 *
 */
@isTest
public class UserSelectorTest {
    public virtual class UserSelectorMock implements UserSelector.IUserSelector{
        public virtual User selectUserInfoById(Id userId){
            return new User();
        }
        public virtual List<User> selectUserInfoByIds(Set<Id> userIds){
            return new List<User>();
        }
        public virtual List<User> selectUserByProfiles(Set<String> profiles){
            return new List<User>();
        }
        public virtual List<User> selectUserByEmail(Set<String> emails){
            return new List<User>();
        }
        public virtual List<User> selectMemberPortalGuestByEmail(Set<String> emails){
            return new List<User>();
        }
        public virtual List<User> selectMemberPortalGuestByMobilePhone(Set<String> mobilePhones){ return new List<User>(); }
        public virtual List<User> selectActiveUserByProfileAndName(String profileName, String userName){ return new List<User>(); }
        public virtual List<User> selectOwnerEligibilityByIds(Set<Id> userIds){ return new List<User>(); }
    }
    @isTest
    static void selectUserInfoById(){
        UserSelector.selectUserInfoById(null);

        UserSelector.setInstance(new UserSelectorMock());
        UserSelector.selectUserInfoById(null);
    }
    @isTest
    static void selectUserInfoByIds(){
        UserSelector.selectUserInfoByIds(new Set<Id>());

        UserSelector.setInstance(new UserSelectorMock());
        UserSelector.selectUserInfoByIds(new Set<Id>());
    }
    @isTest
    static void selectUserByProfiles(){
        UserSelector.selectUserByProfiles(new Set<String>());

        UserSelector.setInstance(new UserSelectorMock());
        UserSelector.selectUserByProfiles(new Set<String>());
    }

    @isTest
    static void selectUserByEmail(){
        UserSelector.selectUserByEmail(new Set<String>{'test@example.com'});

        UserSelector.setInstance(new UserSelectorMock());
        UserSelector.selectUserByEmail(new Set<String>{'test@example.com'});
    }

    @isTest
    static void selectMemberPortalGuestByEmail(){
        UserSelector.selectMemberPortalGuestByEmail(new Set<String>{'guest@example.com'});

        UserSelector.setInstance(new UserSelectorMock());
        UserSelector.selectMemberPortalGuestByEmail(new Set<String>{'guest@example.com'});
    }

    // Covers the real implementation and the mock path of selectMemberPortalGuestByMobilePhone.
    @isTest
    static void selectMemberPortalGuestByMobilePhone(){
        List<User> realResult = UserSelector.selectMemberPortalGuestByMobilePhone(new Set<String>{'+0000000000'});
        Assert.isNotNull(realResult, 'Real selector should return a non-null list');
        Assert.areEqual(0, realResult.size(), 'No portal user should match the dummy mobile number');

        UserSelector.setInstance(new UserSelectorMock());
        List<User> mockResult = UserSelector.selectMemberPortalGuestByMobilePhone(new Set<String>{'+0000000000'});
        Assert.areEqual(0, mockResult.size(), 'Mock should return an empty list');
    }

    // Covers the real implementation and the mock path of selectActiveUserByProfileAndName —
    // added for RegistrationAccountService.ensureInternalAccountOwner's fallback-owner lookup
    // (needs a specific User, not just any active User sharing the Profile).
    @isTest
    static void selectActiveUserByProfileAndName(){
        List<User> realResult = UserSelector.selectActiveUserByProfileAndName('System Administrator', 'Definitely Not A Real User Name');
        Assert.isNotNull(realResult, 'Real selector should return a non-null list');
        Assert.areEqual(0, realResult.size(), 'No user should match this dummy profile/name combination');

        UserSelector.setInstance(new UserSelectorMock());
        List<User> mockResult = UserSelector.selectActiveUserByProfileAndName('System Administrator', 'Definitely Not A Real User Name');
        Assert.areEqual(0, mockResult.size(), 'Mock should return an empty list');
    }

    // Covers the public no-arg constructor.
    @isTest
    static void constructorInstantiates(){
        Assert.isNotNull(new UserSelector(), 'Constructor should instantiate');
    }
}
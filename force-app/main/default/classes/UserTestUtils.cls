/**
 * Description:
 * Utility methods for working with User objects in test classes. These methods
 * can only be used with test classes.
 *
 * History:
 * 09/08/2025 - John Michael Mahaguay
 * Initial Version.
 * 
 **/
@isTest(SeeAllData=false)
public class UserTestUtils {

    public static final String PROFILE_NAME_BANYAN_SYSTEM_ADMINISTRATOR = 'Banyan System Admin';

    private static Map<String, Profile> mapNameProfile = new Map<String, Profile>();
    static {
        for(Profile p : [SELECT Id, Name FROM Profile]) {
            mapNameProfile.put(p.Name, p);
        }
    }

    /**
     * Returns a User record for a given User alias.
     **/
    public static User getUserByAlias(String alias) {
     	Map<String, User> mapUsers = getUsersByAlias(new List<String> {alias});
        return mapUsers.get(alias);
    }

    /**
     * Returns a Map, with the User Alias as the key, of User records for a given
     * list of User aliases.
     **/
    public static Map<String, User> getUsersByAlias(List<String> listAliases) {
        String query = 'SELECT Id, Name, Email, FirstName, LastName, UserRoleId, ProfileId, IsActive, Alias';
        query += ' FROM User';
        query += ' WHERE Alias =: listAliases';

        Map<String, User> mapUsers = new Map<String, User>();
        List<User> listUsers = Database.query(query);
        for (User u : listUsers) {
            mapUsers.put(u.Alias, u);
        }
        return mapUsers;

    }


    /**
    * This method allow a list of user records to be inserted in such a way as to avoid the
    * MIXED_DML_OPERATION that will occur when you are inserting a User record in a test.
    **/
	public static void insertUsers(List<User> listUsers) {
        System.runAs(getCurrentUser()) {
            insert listUsers;
        }
    }

    /**
    * This method allow a list of user records to be updated in such a way as to avoid the
    * MIXED_DML_OPERATION that will occur when you are updating a User record in a test.
    **/
    public static void updateUsers(List<User> listUsers) {
        System.runAs(getCurrentUser()) {
            update listUsers;
        }
    }

    /**
     * Creates a Banyan System Administrator User.
     **/
    public static User createTestSysAdminUser(String alias){
        User u = createTestUserWithBasicInformation(getProfileBanyanSystemAdministrator().Id, alias);
        return u;
    }

	/**
    * Creates a basic test user.
    **/
    public static User createTestUserWithBasicInformation(Id profileId, String alias) {
        User u = new User();
        u.ProfileId = profileId;
        u.Alias = alias;
        u.Email = alias + '@banyangroup.com.test';
        u.EmailEncodingKey = 'UTF-8';
        u.FirstName = 'Test';
        u.LastName= alias;
        u.languagelocalekey='en_US';
        u.localesidkey='en_US';
        u.timezonesidkey='America/Los_Angeles';
        u.UserName= alias + '@banyangroup.com.test.' + UserInfo.getOrganizationId();

        return u;
    }
    /**
    * Adds a User to a Permission Set for a given Permission Set name.
    **/
    public static void addUserToPermissionSet(Id userId, String permissionSetName){
        String query = 'SELECT Id, Name FROM PermissionSet WHERE Name =: permissionSetName';
        List<PermissionSet> listPs = Database.query(query);

        if (listPs.isEmpty()) {
            NoDataFoundException eNoDataFound = new NoDataFoundException();
            eNoDataFound.setMessage('Permission set \'' + permissionSetName + '\' is not found.');
            throw eNoDataFound;
        }

        PermissionSet ps = listPs.get(0);
        System.debug('ps: ' + ps);
        PermissionSetAssignment psa = new PermissionSetAssignment ();
        psa.AssigneeId = userId;
        psa.PermissionSetId = ps.Id;
        // We are adding these runAs() to avoid potential MIXED_DML_OPERATION errors that can occur since
        // we are adding to a Permission Set and then potentially updating other objects.
        User uSetUp = UserTestUtils.getCurrentUser();
        System.runAs(uSetUp) {
            insert psa;
        }
        System.debug('psa: ' + psa);
    }

    /**
    * Adds a User to a Permission Set for a given Permission Set name.
    **/
    public static void assignCustomPermissionToUser(Id userId, String permissionSetName, String customPermissionName){
        
        // We are adding these runAs() to avoid potential MIXED_DML_OPERATION errors that can occur since
        // we are adding to a Permission Set and then potentially updating other objects.
        User uSetUp = UserTestUtils.getCurrentUser();
        System.runAs(uSetUp) {
            PermissionSet ps = new PermissionSet(Label = permissionSetName, Name = permissionSetName);
            insert ps;

            SetupEntityAccess sea = new SetupEntityAccess( ParentId = ps.Id, SetupEntityId = [SELECT Id FROM CustomPermission WHERE DeveloperName =: customPermissionName].Id );
            insert sea;

            PermissionSetAssignment psa = new PermissionSetAssignment( AssigneeId = userId, PermissionSetId = ps.Id );
            insert psa;
        }
        
    }

    /**
     * Returns the current User
     **/
    public static User getCurrentUser(){
        Id currentUserId = UserInfo.getUserId();
        return getUser(currentUserId);
    }

    /* Uhmmm, is there somewhere else where we are perhaps doing something similar to this ? */
    public static Set<Id> getUsersInProfile(Id profileId) {
        return new Map<Id, User>([SELECT Id, Name, Email, FirstName, LastName, UserRoleId, ProfileId, IsActive
        FROM User Where ProfileId = : profileId]).keySet();
    }

    /* Uhmmm, is there somewhere else where we are perhaps doing something similar to this ? */
    public static User getUser(Id userId) {
        List<User> userList = [SELECT Id, Name,  Email, FirstName, LastName, UserRoleId, ProfileId, IsActive, ContactId, Contact.AccountId
                                FROM User Where Id = : userId];
        if (userList.isEmpty()) {
            throw new CustomException('User not Found for Id : '+userId);
        }
        return userList.get(0);
    }

    /**
     * Getter method that returns a Map of users by a set of Ids provided.
     **/
    public static Map<Id, User> getUsers(Set<Id> userIds){
        Map<Id, User> mapIdUsers = new Map<Id, User>([SELECT Id, Name,  Email, FirstName, LastName, UserRoleId, ProfileId, IsActive, ContactId, Contact.AccountId
                                                        FROM User Where Id IN: userIds]);
        if (mapIdUsers.isEmpty()) {
            throw new CustomException('Users not Found for these Ids : '+userIds);
        }

        return mapIdUsers;
    }

    private static Profile getProfileBanyanSystemAdministrator() {
        Profile p = getProfileByName(PROFILE_NAME_BANYAN_SYSTEM_ADMINISTRATOR);
        return p;
    }

    private static Profile getProfileByName(String profileName) {
        Profile p = mapNameProfile.get(profileName);
        if (p == null) {
            // We want to throw an Exception if the Profile cannot be found.
            CustomException eNoDataFound = new CustomException();
            eNoDataFound.setMessage('Unable to get Profile information for profile name ' + profileName);
            throw eNoDataFound;
        }
        return p;
    }
}
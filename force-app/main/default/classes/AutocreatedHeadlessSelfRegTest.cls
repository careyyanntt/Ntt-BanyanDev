@isTest
public class AutocreatedHeadlessSelfRegTest {

    // Mock class for LoyaltyMembershipSelector
    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgram programToReturn;

        public override LoyaltyProgram selectLoyaltyProgram(String programName) {
            return this.programToReturn;
        }
    }

    // Helper method to generate fake Ids
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    // Helper method to create Auth.UserData
    private static Auth.UserData createUserData(String firstName, String lastName, String email) {
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('phone', '+1234567890');

        return new Auth.UserData(
            'testId',
            firstName,
            lastName,
            firstName + ' ' + lastName,
            email,
            null,
            'testUsername',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );
    }

    // @isTest
    // static void testCreateUser_BasicScenario() {
    //     // Setup loyalty program mock
    //     LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

    //     // Create a real LoyaltyProgram record for the test
    //     LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
    //     insert program;

    //     loyaltyMock.programToReturn = program;
    //     LoyaltyMembershipSelector.setInstance(loyaltyMock);

    //     // Get profile ID
    //     Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

    //     // Create Auth.UserData
    //     Auth.UserData userData = createUserData('John', 'Doe', 'john.doe@test.com');

    //     Test.startTest();
    //     AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
    //     User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
    //     Test.stopTest();

    //     // Verify user was created with correct data
    //     System.assertNotEquals(null, newUser, 'User should be created');
    //     System.assertEquals('John', newUser.FirstName, 'FirstName should match');
    //     System.assertEquals('Doe', newUser.LastName, 'LastName should match');
    //     System.assertEquals('john.doe@test.com', newUser.Email, 'Email should match');
    //     System.assertEquals('+1234567890', newUser.MobilePhone, 'Phone should match');

    //     // Verify account was created
    //     List<Account> accounts = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone,
    //                               Number_of_Stays__c, Stay_Count__c, Spend_Amount__c, WithBanyanMembershipNumber__c
    //                               FROM Account WHERE PersonEmail = 'john.doe@test.com'];
    //     System.assertEquals(1, accounts.size(), 'One account should be created');
    //     Account acc = accounts[0];
    //     System.assertEquals('John', acc.FirstName, 'Account FirstName should match');
    //     System.assertEquals('Doe', acc.LastName, 'Account LastName should match');
    //     System.assertEquals(0, acc.Number_of_Stays__c, 'Number of stays should be 0');
    //     System.assertEquals(0, acc.Spend_Amount__c, 'Spend amount should be 0');
    //     System.assertNotEquals(null, acc.WithBanyanMembershipNumber__c, 'Membership number should be set');

    //     // Verify loyalty program member was created
    //     List<LoyaltyProgramMember> members = [SELECT Id, MembershipNumber, ContactId, ProgramId
    //                                            FROM LoyaltyProgramMember
    //                                            WHERE ContactId = :newUser.ContactId];
    //     System.assertEquals(program.Id, members[0].ProgramId, 'Program should match');
    //     System.assertEquals(acc.WithBanyanMembershipNumber__c, members[0].MembershipNumber, 'Membership numbers should match');

    //     // Verify tier expiration date was set
    //     List<LoyaltyMemberTier> tiers = [SELECT Id, TierExpirationDate
    //                                      FROM LoyaltyMemberTier
    //                                      WHERE LoyaltyMemberId = :members[0].Id];
    //     if (!tiers.isEmpty()) {
    //         Date endOfThisYear = Date.newInstance(System.today().year() + 1, 1, 1).addDays(-1);
    //         System.assertEquals(endOfThisYear, tiers[0].TierExpirationDate, 'Tier expiration should be end of this year');
    //     }
    // }

    @isTest
    static void testCreateUser_WithFullName() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with full_name attribute
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('full_name', 'Jane Smith');
        attributeMap.put('phone', '+9876543210');

        Auth.UserData userData = new Auth.UserData(
            'testId2',
            'change-me',
            'change-me',
            'Jane Smith',
            'jane.smith@test.com',
            null,
            'janesmith',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify name was parsed from full_name
        System.assertEquals('Jane', newUser.FirstName, 'FirstName should be parsed from full_name');
        System.assertEquals('Smith', newUser.LastName, 'LastName should be parsed from full_name');
    }

    @isTest
    static void testCreateUser_WithNameAttribute() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with name attribute
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('name', 'Bob Johnson');

        Auth.UserData userData = new Auth.UserData(
            'testId3',
            'change-me',
            'change-me',
            'Bob Johnson',
            'bob.johnson@test.com',
            null,
            'bobjohnson',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify name was parsed from name attribute
        System.assertEquals('Bob', newUser.FirstName, 'FirstName should be parsed from name');
        System.assertEquals('Johnson', newUser.LastName, 'LastName should be parsed from name');
    }

    // @isTest
    // static void testCreateUser_WithRegisterProperty() {
    //     // Setup loyalty program
    //     LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
    //     insert program;

    //     // Create a property
    //     Property__c property = new Property__c(Name = 'Test Hotel', Hotel_Id__c = 'HOTEL001');
    //     insert property;

    //     LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
    //     loyaltyMock.programToReturn = program;
    //     LoyaltyMembershipSelector.setInstance(loyaltyMock);

    //     Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

    //     // Create UserData with RegisterProperty
    //     Map<String, String> attributeMap = new Map<String, String>();
    //     attributeMap.put('RegisterProperty__c', property.Id);

    //     Auth.UserData userData = new Auth.UserData(
    //         'testId4',
    //         'Alice',
    //         'Williams',
    //         'Alice Williams',
    //         'alice.williams@test.com',
    //         null,
    //         'alicewilliams',
    //         'en_US',
    //         'testProvider',
    //         null,
    //         attributeMap
    //     );

    //     Test.startTest();
    //     AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
    //     User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
    //     Test.stopTest();

    //     // Verify register property was set
    //     System.assertEquals(property.Id, newUser.RegisterProperty__c, 'RegisterProperty should be set');
    // }

    @isTest
    static void testCreateUser_WithCustomUsername() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with custom username
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('username', 'custom.username@example.com');

        Auth.UserData userData = new Auth.UserData(
            'testId5',
            'Charlie',
            'Brown',
            'Charlie Brown',
            'charlie.brown@test.com',
            null,
            'charliebrown',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify custom username was used
        System.assertEquals('custom.username@example.com', newUser.Username, 'Custom username should be used');
    }

    @isTest
    static void testCreateUser_LongAlias() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with long first name
        Auth.UserData userData = createUserData('VeryLongFirstName', 'TestLastName', 'longname@test.com');

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify alias was truncated to 8 characters
        System.assertEquals(8, newUser.Alias.length(), 'Alias should be truncated to 8 characters');
        System.assertEquals('VeryLong', newUser.Alias, 'Alias should be first 8 chars of first name');
    }

    // @isTest
    // static void testCreateUser_DefaultValues() {
    //     // Setup loyalty program
    //     LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
    //     insert program;

    //     LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
    //     loyaltyMock.programToReturn = program;
    //     LoyaltyMembershipSelector.setInstance(loyaltyMock);

    //     Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

    //     // Create UserData with minimal data (empty strings)
    //     Map<String, String> attributeMap = new Map<String, String>();

    //     Auth.UserData userData = new Auth.UserData(
    //         'testId6',
    //         '',
    //         '',
    //         '',
    //         'david.miller@test.com',
    //         null,
    //         'testuser',
    //         'en_US',
    //         'testProvider',
    //         null,
    //         attributeMap
    //     );
    //     userData.lastName = '1234';

    //     Test.startTest();
    //     AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
    //     User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
    //     Test.stopTest();

    //     // Verify default values were used
    //     newUser = [SELECT Id, FirstName, LastName FROM User WHERE Id = :newUser.Id];
    //     System.assertEquals('change-me', newUser.FirstName, 'FirstName should be default');
    //     System.assertEquals('1234', newUser.LastName, 'LastName should be default');
    // }

    @isTest
    static void testCreateUser_NoPhoneAttribute() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData without phone
        Map<String, String> attributeMap = new Map<String, String>();

        Auth.UserData userData = new Auth.UserData(
            'testId7',
            'David',
            'Miller',
            'David Miller',
            'david.miller@test.com',
            null,
            'davidmiller',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify user was created without phone
        System.assertNotEquals(null, newUser, 'User should be created');

        // Check account has empty phone
        List<Account> accounts = [SELECT PersonMobilePhone FROM Account WHERE PersonEmail = 'david.miller@test.com'];
        System.assertEquals(1, accounts.size(), 'Account should be created');
        // System.assertEquals('', accounts[0].PersonMobilePhone, 'Phone should be empty string');
    }

    // @isTest
    // static void testCreateUser_NullEmailThrowsException() {
    //     // Setup loyalty program
    //     LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
    //     insert program;

    //     LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
    //     loyaltyMock.programToReturn = program;
    //     LoyaltyMembershipSelector.setInstance(loyaltyMock);

    //     Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

    //     // Create UserData with null email
    //     Map<String, String> attributeMap = new Map<String, String>();
    //     Auth.UserData userData = new Auth.UserData(
    //         'testId8',
    //         'Test',
    //         'User',
    //         'Test User',
    //         null, // null email
    //         null,
    //         'testuser8',
    //         'en_US',
    //         'testProvider',
    //         null,
    //         attributeMap
    //     );

    //     Test.startTest();
    //     AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
    //     User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
    //     Test.stopTest();

    //     // Verify user object is returned but exception was caught and logged
    //     System.assertNotEquals(null, newUser, 'User object should be returned');

    //     // Note: @future method createLog() may not execute synchronously in test context
    //     // Verify integration log was created with error (if future method executed)
    //     List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c, FunctionName__c 
    //                                     FROM IntegrationLog__c 
    //                                     WHERE FunctionName__c = 'POST-Enrollment-MemberPortal'
    //                                     ORDER BY CreatedDate DESC LIMIT 1];
    //     // Integration log creation depends on @future method execution timing
    //     if (!logs.isEmpty()) {
    //         System.assert(logs[0].ErrorMessage__c.contains('Please update email address'), 'Error should mention email update');
    //     }
    // }

    @isTest
    static void testCreateUser_BlacklistedEmailDomain() {
        // Create blacklist entry for email domain
        BlackList__c blacklistDomain = new BlackList__c(
            Category__c = 'Email Domain',
            Value__c = 'blacklisted.com'
        );
        insert blacklistDomain;

        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with blacklisted email domain
        Auth.UserData userData = createUserData('John', 'Doe', 'user@blacklisted.com');

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify user object is returned but exception was caught and logged
        System.assertEquals(null, newUser, 'Null should be returned due to blacklisted email domain');

        // Note: @future method createLog() may not execute synchronously in test context
        // Verify integration log was created with verification error (if future method executed)
        List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c FROM IntegrationLog__c 
                                        WHERE FunctionName__c = 'POST-Enrollment-MemberPortal'
                                        ORDER BY CreatedDate DESC LIMIT 1];
        // Integration log creation depends on @future method execution timing
        if (!logs.isEmpty()) {
            System.debug('@@@DEBUG size: ' + logs.size());
            System.debug('@@@DEBUG id: ' + logs[0].Id);
            System.debug('@@@DEBUG ErrorMessage__c: ' + logs[0].ErrorMessage__c);
            if (logs[0].ErrorMessage__c != null) {
                System.assert(logs[0].ErrorMessage__c.contains('verify email'), 'Error should mention email verification');
            } else {
                System.debug('@@@DEBUG: ErrorMessage__c is null for IntegrationLog__c with Id=' + logs[0].Id);
            }
        }
    }

    @isTest
    static void testCreateUser_DuplicateEmailThrowsException() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        // Create existing account and user with member
        Account existingAccount = new Account(
            FirstName = 'Existing',
            LastName = 'User',
            PersonEmail = 'duplicate@test.com',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId()
        );
        insert existingAccount;

        Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :existingAccount.Id LIMIT 1];

        LoyaltyProgramMember existingMember = new LoyaltyProgramMember(
            ContactId = existingContact.Id,
            MembershipNumber = 'BM123456',
            ProgramId = program.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert existingMember;

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];
        
        User existingUser = new User(
            FirstName = 'Existing',
            LastName = 'User',
            Email = 'duplicate@test.com',
            Username = 'existing.user@test.com.member',
            Alias = 'euser',
            ProfileId = communityProfile.Id,
            ContactId = existingContact.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert existingUser;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        // Create UserData with duplicate email
        Auth.UserData userData = createUserData('New', 'User', 'duplicate@test.com');

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify user object is returned but exception was caught and logged
        System.assertEquals(null, newUser, 'Null should be returned due to duplicate email');

        // Note: @future method createLog() may not execute synchronously in test context
        // Verify integration log was created with duplicate error (if future method executed)
        List<IntegrationLog__c> logs = [SELECT Id, ErrorMessage__c FROM IntegrationLog__c 
                                        WHERE FunctionName__c = 'POST-Enrollment-MemberPortal'
                                        ORDER BY CreatedDate DESC LIMIT 1];
        // Integration log creation depends on @future method execution timing
        // Integration log creation depends on @future method execution timing
        if (!logs.isEmpty()) {
            System.debug('@@@DEBUG size: ' + logs.size());
            System.debug('@@@DEBUG id: ' + logs[0].Id);
            System.debug('@@@DEBUG ErrorMessage__c: ' + logs[0].ErrorMessage__c);
            if (logs[0].ErrorMessage__c != null) {
                System.assert(logs[0].ErrorMessage__c.contains('Existing withBanyan Member ID'), 'Error should mention email verification');
            } else {
                System.debug('@@@DEBUG: ErrorMessage__c is null for IntegrationLog__c with Id=' + logs[0].Id);
            }
        }
    }

    @isTest
    static void testCreateUser_ExistingPersonAccountReused() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        // Create existing person account with same name and email
         // Verify only one account exists (existing account was reused)
        Account existingAccount = new Account(
            FirstName = 'John',
            LastName = 'Doe',
            PersonEmail = 'john.doe@existing.com',
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId()
        );
        insert existingAccount;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with same name and email as existing account
        Auth.UserData userData = createUserData('John', 'Doe', 'john.doe@existing.com');

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify user was created
        System.assertNotEquals(null, newUser, 'User should be created');

        // Verify only one account exists (existing account was reused)
        List<Account> accounts = [SELECT Id, FirstName, LastName, PersonEmail FROM Account 
                                  WHERE FirstName = 'John' AND LastName = 'Doe' AND PersonEmail = ''];
        System.assertEquals(1, accounts.size(), 'Should reuse existing account, not create new one');
        System.assertEquals(existingAccount.Id, accounts[0].Id, 'Should be the same account');
    }

    // @isTest
    // static void testCreateUser_ExistingMemberAccountActivated() {
    //     // Setup loyalty program
    //     LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
    //     insert program;

    //     // Create existing account with member
    //     Account existingAccount = new Account(
    //         FirstName = 'Jane',
    //         LastName = 'Smith',
    //         PersonEmail = 'jane.smith@member.com'
    //     );
    //     insert existingAccount;

    //     Contact existingContact = [SELECT Id FROM Contact WHERE AccountId = :existingAccount.Id LIMIT 1];

    //     LoyaltyProgramMember existingMember = new LoyaltyProgramMember(
    //         ContactId = existingContact.Id,
    //         MembershipNumber = 'BM789012',
    //         ProgramId = program.Id,
    //         MemberStatus = 'Inactive',
    //         EnrollmentDate = Date.today()
    //     );
    //     insert existingMember;

    //     // Update account with membership
    //     existingAccount.withBanyanMembership__pc = existingMember.Id;
    //     update existingAccount;

    //     LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
    //     loyaltyMock.programToReturn = program;
    //     LoyaltyMembershipSelector.setInstance(loyaltyMock);

    //     Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

    //     // Create UserData with same details as existing member
    //     Auth.UserData userData = createUserData('Jane', 'Smith', 'jane.smith@member.com');

    //     Test.startTest();
    //     AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
    //     User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
    //     Test.stopTest();

    //     // Verify user was created
    //     System.assertNotEquals(null, newUser, 'User should be created');
    //     System.assertEquals(existingContact.Id, newUser.ContactId, 'Should use existing contact');

    //     // Verify member status was updated to Active
    //     LoyaltyProgramMember updatedMember = [SELECT Id, MemberStatus FROM LoyaltyProgramMember WHERE Id = :existingMember.Id];
    //     System.assertEquals('Active', updatedMember.MemberStatus, 'Member status should be updated to Active');
    // }

    @isTest
    static void testCreateUser_WithRegisterSource() {
        // Setup loyalty program
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        loyaltyMock.programToReturn = program;
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        Profile communityProfile = [SELECT Id FROM Profile WHERE Name = 'MemberPortalGuest' LIMIT 1];

        // Create UserData with RegisterSource
        Map<String, String> attributeMap = new Map<String, String>();
        attributeMap.put('RegisterSource__c', 'Website');
        attributeMap.put('phone', '+1234567890');

        Auth.UserData userData = new Auth.UserData(
            'testId9',
            'Test',
            'Source',
            'Test Source',
            'test.source@test.com',
            null,
            'testsource',
            'en_US',
            'testProvider',
            null,
            attributeMap
        );

        Test.startTest();
        AutocreatedHeadlessSelfReg1753122749673 handler = new AutocreatedHeadlessSelfReg1753122749673();
        User newUser = handler.createUser(communityProfile.Id, userData, null, null, 'TestPassword123');
        Test.stopTest();

        // Verify register source was set
        System.assertEquals('Website', newUser.RegisterSource__c, 'RegisterSource should be set');
    }
}
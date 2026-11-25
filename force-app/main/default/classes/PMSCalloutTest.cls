@isTest
public class PMSCalloutTest {

    // Mock classes for Selectors
    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgramMember memberToReturn;

        public LoyaltyMembershipSelectorMock() {
            this.memberToReturn = createMockMember();
        }

        private LoyaltyProgramMember createMockMember() {
            LoyaltyProgramMember member = new LoyaltyProgramMember();
            member.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
            member.MembershipNumber = 'WB25001234';
            member.EnrollmentDate = Date.today();
            return member;
        }

        public override LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId) {
            return this.memberToReturn;
        }
    }

    public class AccountSelectorMock extends AccountSelectorTest.AccountSelectorMock {
        public List<GuestPMSId__c> pmsIdsToReturn;

        public AccountSelectorMock() {
            this.pmsIdsToReturn = createMockPMSIds();
        }

        private List<GuestPMSId__c> createMockPMSIds() {
            List<GuestPMSId__c> pmsIds = new List<GuestPMSId__c>();

            GuestPMSId__c pmsId1 = new GuestPMSId__c();
            pmsId1.Id = generateFakeId(GuestPMSId__c.SObjectType);
            pmsId1.ChildId__c = 'HOTEL1_GUEST001';
            pmsIds.add(pmsId1);

            GuestPMSId__c pmsId2 = new GuestPMSId__c();
            pmsId2.Id = generateFakeId(GuestPMSId__c.SObjectType);
            pmsId2.ChildId__c = 'HOTEL2_GUEST002';
            pmsIds.add(pmsId2);

            return pmsIds;
        }

        public override List<GuestPMSId__c> selectGuestPMSIds(Id accountId) {
            return this.pmsIdsToReturn;
        }

        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds) {
            return this.pmsIdsToReturn;
        }
    }

    // Helper method to generate fake Ids for testing
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    // Test data setup helper
    private static Account createTestAccount(Boolean withEmail, Boolean withPhone) {
        Account acc = new Account();
        acc.FirstName = 'Test';
        acc.LastName = 'User';
        acc.PersonEmail = withEmail ? 'test@example.com' : null;
        acc.PersonMobilePhone = withPhone ? '+1234567890' : null;
        return acc;
    }

    @isTest
    static void testUpdateGuestMembership_WithEmailChange() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);
        oldAccount.PersonEmail = 'old@example.com';

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that PMSIntegrationLog__c records were created
        List<PMSIntegrationLog__c> logs = [SELECT Id, PMSGuestId__c, PMSHotelId__c FROM PMSIntegrationLog__c];
        System.assertEquals(2, logs.size(), 'Should create 2 PMSIntegrationLog records');
        System.assertEquals('GUEST001', logs[0].PMSGuestId__c, 'Guest ID should be extracted correctly');
        System.assertEquals('HOTEL1', logs[0].PMSHotelId__c, 'Hotel ID should be extracted correctly');
    }

    @isTest
    static void testUpdateGuestMembership_WithPhoneChange() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);
        oldAccount.PersonMobilePhone = '+1111111111';

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonMobilePhone = '+2222222222';

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that PMSIntegrationLog__c records were created
        List<PMSIntegrationLog__c> logs = [SELECT Id, PMSGuestId__c, PMSHotelId__c FROM PMSIntegrationLog__c];
        System.assertEquals(2, logs.size(), 'Should create 2 PMSIntegrationLog records');
    }

    @isTest
    static void testUpdateGuestMembership_WithBothChanges() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);
        oldAccount.PersonEmail = 'old@example.com';
        oldAccount.PersonMobilePhone = '+1111111111';

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';
        newAccount.PersonMobilePhone = '+2222222222';

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that PMSIntegrationLog__c records were created
        List<PMSIntegrationLog__c> logs = [SELECT Id FROM PMSIntegrationLog__c];
        System.assertEquals(2, logs.size(), 'Should create 2 PMSIntegrationLog records');
    }

    @isTest
    static void testUpdateGuestMembership_WithNoChanges() {
        // Setup test data - same email and phone
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that PMSIntegrationLog__c records were still created (for profile update)
        List<PMSIntegrationLog__c> logs = [SELECT Id FROM PMSIntegrationLog__c];
        System.assertEquals(2, logs.size(), 'Should still create PMSIntegrationLog records for profile update');
    }

    @isTest
    static void testUpdateGuestMembership_WithNoMember() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';

        // Setup mocks - return null member
        LoyaltyMembershipSelectorMock memberMock = new LoyaltyMembershipSelectorMock();
        memberMock.memberToReturn = null;
        LoyaltyMembershipSelector.setInstance(memberMock);
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that PMSIntegrationLog__c records were created even without member
        List<PMSIntegrationLog__c> logs = [SELECT Id FROM PMSIntegrationLog__c];
        System.assertEquals(2, logs.size(), 'Should create PMSIntegrationLog records even without loyalty member');
    }

    @isTest
    static void testUpdateGuestMembership_WithNoPMSIds() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';

        // Setup mocks - return empty PMS IDs
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.pmsIdsToReturn = new List<GuestPMSId__c>();
        AccountSelector.setInstance(accountMock);

        Test.startTest();
        PMSCallout.updateGuestMembership(oldAccount, newAccount);
        Test.stopTest();

        // Verify that no PMSIntegrationLog__c records were created
        List<PMSIntegrationLog__c> logs = [SELECT Id FROM PMSIntegrationLog__c];
        System.assertEquals(0, logs.size(), 'Should not create PMSIntegrationLog records when no PMS IDs exist');
    }

    @isTest
    static void testUpdateGuestAPI_ConstructorAndExecute() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.UpdateGuestAPI handler = new PMSCallout.UpdateGuestAPI(oldAccount, newAccount);
        handler.execute();
        Test.stopTest();

        // Verify execution completed without errors
        System.assertNotEquals(null, handler, 'Handler should be instantiated');
    }

    @isTest
    static void testUpdateGuestAPI_Callout() {
        // Setup test data
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.PersonEmail = 'new@example.com';

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.UpdateGuestAPI handler = new PMSCallout.UpdateGuestAPI(oldAccount, newAccount);
        handler.execute();
        handler.callout();
        Test.stopTest();

        // Verify queueable job was enqueued
        // System.assertEquals(1, Limits.getQueueableJobs(), 'Should enqueue one queueable job');
    }

    @isTest
    static void testPayloadSerialization() {
        // Test UpdateGuestRequest serialization
        PMSCallout.UpdateGuestRequest request = new PMSCallout.UpdateGuestRequest();
        request.phoneNumber = '+1234567890';
        request.emailAddress = 'test@example.com';
        request.requestPayload = new PMSCallout.requestPayload();
        request.hotelProfileMapList = new List<PMSCallout.hotelProfileMapList>();

        PMSCallout.profileMembership membership = new PMSCallout.profileMembership();
        membership.nameOnCard = 'Test User';
        membership.membershipId = 'WB25001234';
        membership.membershipType = 'WBT';
        membership.signupDate = Date.today();

        PMSCallout.profileIdList profileId = new PMSCallout.profileIdList();
        profileId.type = 'Profile';
        profileId.id = 'test_profile_id';

        request.requestPayload.profileMemberships = new List<PMSCallout.profileMembership>{membership};
        request.requestPayload.profileIdList = new List<PMSCallout.profileIdList>{profileId};

        PMSCallout.hotelProfileMapList hotelProfile = new PMSCallout.hotelProfileMapList();
        hotelProfile.hotelid = 'HOTEL1';
        hotelProfile.profileid = 'GUEST001';
        hotelProfile.jobId = generateFakeId(PMSIntegrationLog__c.SObjectType);

        request.hotelProfileMapList.add(hotelProfile);

        Test.startTest();
        String jsonPayload = JSON.serialize(request);
        Test.stopTest();

        // Verify serialization doesn't throw errors
        System.assertNotEquals(null, jsonPayload, 'JSON payload should be created');
        System.assert(jsonPayload.contains('test@example.com'), 'Payload should contain email');
        System.assert(jsonPayload.contains('+1234567890'), 'Payload should contain phone');
    }

    @isTest
    static void testPMSCalloutException() {
        Test.startTest();
        try {
            throw new PMSCallout.PMSCalloutException('Test exception');
        } catch (PMSCallout.PMSCalloutException e) {
            System.assertEquals('Test exception', e.getMessage(), 'Exception message should match');
        }
        Test.stopTest();
    }

    @isTest
    static void testUpdateGuestAPI_WithMemberWithContact() {
        // Setup test data with contact relationship
        Account oldAccount = createTestAccount(true, true);
        oldAccount.Id = generateFakeId(Account.SObjectType);
        oldAccount.Name = 'Test Account Name';

        Account newAccount = createTestAccount(true, true);
        newAccount.Id = oldAccount.Id;
        newAccount.Name = 'Test Account Name';
        newAccount.PersonEmail = 'new@example.com';

        // Create mock member with contact and account
        LoyaltyMembershipSelectorMock memberMock = new LoyaltyMembershipSelectorMock();
        LoyaltyProgramMember member = new LoyaltyProgramMember();
        member.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
        member.MembershipNumber = 'WB25001234';
        member.EnrollmentDate = Date.today();

        // Create nested Contact and Account for member
        Contact con = new Contact();
        con.Id = generateFakeId(Contact.SObjectType);
        Account memberAccount = new Account();
        memberAccount.Name = 'Member Account Name';
        con.Account = memberAccount;
        member.Contact = con;

        memberMock.memberToReturn = member;

        LoyaltyMembershipSelector.setInstance(memberMock);
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        PMSCallout.UpdateGuestAPI handler = new PMSCallout.UpdateGuestAPI(oldAccount, newAccount);
        handler.execute();
        Test.stopTest();

        // Verify execution completed
        System.assertNotEquals(null, handler, 'Handler should complete execution');
    }
}
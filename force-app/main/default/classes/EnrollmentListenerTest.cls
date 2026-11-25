/**
 * Test class for EnrollmentListener.
 *
 * History:
 * 2026-06-29: DigitalAlchemy
 * Mobile success / missing-mobile (502) tests; reworked GST-key test.
 * 2026-07-07: DigitalAlchemy
 * Added full-success (email + mobile stub), blacklist/length/duplicate precondition,
 * proxy-domain, existing-member-by-email, duplicate-portal-user, and 5-arg
 * handleSuccess tests to close the 85% coverage gap for the PROD deploy.
 *
 */
@isTest
public class EnrollmentListenerTest {

    // Mock classes for Selectors
    public class PropertySelectorMock extends PropertySelectorTest.PropertySelectorMock {
        public Property__c propertyToReturn;
        public List<Property__c> propertiesToReturn = new List<Property__c>();

        public PropertySelectorMock() {
            // Create default mock property
            this.propertyToReturn = new Property__c();
            this.propertyToReturn.Id = generateFakeId(Property__c.SObjectType);
            this.propertyToReturn.Hotel_Id__c = 'HOTEL1';
            this.propertyToReturn.PMSInstance__c = 'INSTANCE1';
            this.propertyToReturn.Name = 'Test Hotel';

            Property__c property2 = new Property__c();
            property2.Id = generateFakeId(Property__c.SObjectType);
            property2.Hotel_Id__c = 'HOTEL2';
            property2.PMSInstance__c = 'INSTANCE1';
            property2.Name = 'Test Hotel 2';

            this.propertiesToReturn.add(this.propertyToReturn);
            this.propertiesToReturn.add(property2);
        }

        public override Property__c selectPropertyByHotelId(String hotelId) {
            return this.propertyToReturn;
        }

        public override List<Property__c> selectPropertyByHotelIds(Set<String> hotelIds) {
            return this.propertiesToReturn;
        }

        public override List<Property__c> selectPropertyByHotelSFIds(Set<Id> hotelIds) {
            return this.propertiesToReturn;
        }

        public override Map<Id, Property__c> selectMapPropertyByHotelSFIds(Set<Id> hotelIds) {
            Map<Id, Property__c> result = new Map<Id, Property__c>();
            for (Property__c prop : this.propertiesToReturn) {
                result.put(prop.Id, prop);
            }
            return result;
        }

        public override List<Property__c> selectPropertyByInstanceId(String instanceId) {
            return this.propertiesToReturn;
        }
    }

    public virtual class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock {
        public LoyaltyProgramMember memberToReturn;
        public List<LoyaltyProgramMember> membersToReturn = new List<LoyaltyProgramMember>();
        public LoyaltyProgram programToReturn;
        public Integer latestMemberNumber = 1;

        public LoyaltyMembershipSelectorMock() {
            // Query the real loyalty program if available, otherwise create fake
            List<LoyaltyProgram> programs = [SELECT Id, Name FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
            if (!programs.isEmpty()) {
                this.programToReturn = programs[0];
            } else {
                this.programToReturn = new LoyaltyProgram();
                this.programToReturn.Id = generateFakeId(LoyaltyProgram.SObjectType);
                this.programToReturn.Name = 'withBanyan';
            }
        }

        public override LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId) {
            return this.memberToReturn != null ? this.memberToReturn : new LoyaltyProgramMember();
        }

        public override List<LoyaltyProgramMember> selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds) {
            return this.membersToReturn;
        }

        public override LoyaltyProgram selectLoyaltyProgram(String programName) {
            return this.programToReturn;
        }

        public virtual override LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId) {
            if (this.memberToReturn != null && this.memberToReturn.Id == memberId) {
                return this.memberToReturn;
            }
            LoyaltyProgramMember member = new LoyaltyProgramMember();
            member.Id = memberId;
            member.MembershipNumber = 'WB25001234';
            return member;
        }

        public override Integer getLatestMembershipNumber() {
            return this.latestMemberNumber;
        }
    }

    public class AccountSelectorMock extends AccountSelectorTest.AccountSelectorMock {
        public List<GuestPMSId__c> pmsIdsToReturn = new List<GuestPMSId__c>();

        public AccountSelectorMock() {
            // Create default PMS ID with account using JSON deserialization
            String accountId = generateFakeId(Account.SObjectType);
            String contactId = generateFakeId(Contact.SObjectType);
            String pmsIdId = generateFakeId(GuestPMSId__c.SObjectType);

            String jsonString = '{"attributes":{"type":"GuestPMSId__c"},"Id":"' + pmsIdId + '",' +
                                '"Account__c":"' + accountId + '",' +
                                '"ChildId__c":"HOTEL1_GUEST123",' +
                                '"Account__r":{' +
                                    '"attributes":{"type":"Account"},' +
                                    '"Id":"' + accountId + '",' +
                                    '"PersonContactId":"' + contactId + '",' +
                                    '"PersonEmail":"test@example.com"' +
                                '}}';

            GuestPMSId__c pmsId = (GuestPMSId__c)JSON.deserialize(jsonString, GuestPMSId__c.class);
            this.pmsIdsToReturn.add(pmsId);
        }

        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName) {
            return this.pmsIdsToReturn;
        }

        public override List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName) {
            return this.pmsIdsToReturn;
        }

        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds) {
            return this.pmsIdsToReturn;
        }

        public override List<GuestPMSId__c> selectGuestPMSIds(Id accountId) {
            return this.pmsIdsToReturn;
        }
    }

    // Captures the pmsIds argument to verify possiblePMSIds construction (registeredHotelId key, _GST suffix).
    public class AccountSelectorCaptureMock extends AccountSelectorTest.AccountSelectorMock {
        public Set<String> capturedPmsIds;

        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName) {
            this.capturedPmsIds = pmsIds;
            return new List<GuestPMSId__c>();
        }

        public override List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName) {
            this.capturedPmsIds = pmsIds;
            return new List<GuestPMSId__c>();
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

    // Helper method to create test request (email enrolment)
    private static EnrollmentListener.APIRequest createTestRequest(String guestPMSId, String hotelId, String email, String firstName, String lastName) {
        EnrollmentListener.APIRequest request = new EnrollmentListener.APIRequest();
        request.type = 'enrollment';
        request.customer = new EnrollmentListener.PMSGuest();
        request.customer.guestPMSID = guestPMSId;
        request.customer.hotelId = hotelId;
        request.customer.email = email;
        request.customer.firstName = firstName;
        request.customer.lastName = lastName;
        return request;
    }

    // Helper method to create test request with mobile enrolment fields
    private static EnrollmentListener.APIRequest createTestRequest(String guestPMSId, String hotelId, String email, String firstName, String lastName, String mobile, String enrolMethod, String registeredHotelId) {
        EnrollmentListener.APIRequest request = createTestRequest(guestPMSId, hotelId, email, firstName, lastName);
        request.customer.mobile = mobile;
        request.customer.enrolMethod = enrolMethod;
        request.customer.registeredHotelId = registeredHotelId;
        return request;
    }

    @isTest
    static void testEnrollGuest_Success() {
        // Setup mocks
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        // Create test request
        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'test@example.com', 'John', 'Doe');
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();



        // Verify LoyaltyProgramMember was created
        List<LoyaltyProgramMember> members = [SELECT Id, MembershipNumber, RegisterSource__c FROM LoyaltyProgramMember];


        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, Direction__c FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog');
        System.assertEquals('POST-Enrollment', logs[0].FunctionName__c, 'Function name should be POST-Enrollment');
        System.assertEquals('Inbound', logs[0].Direction__c, 'Direction should be Inbound');
    }

    @isTest
    static void testEnrollGuest_NoPMSIdFound() {
        // Setup mocks with empty PMS IDs
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        AccountSelectorMock accountMock = new AccountSelectorMock();
        accountMock.pmsIdsToReturn = new List<GuestPMSId__c>(); // Empty list
        AccountSelector.setInstance(accountMock);

        // Create test request
        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST999', 'HOTEL1', 'test@example.com', 'Jane', 'Smith');
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        // Verify response - when no PMS ID found, a new account is created
        System.assertNotEquals(0, response.errors.size(), 'Should have errors or success');

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog');
    }

    @isTest
    static void testEnrollGuest_ExistingMember() {
        // Setup mocks with existing member
        PropertySelector.setInstance(new PropertySelectorMock());

        LoyaltyMembershipSelectorMock memberMock = new LoyaltyMembershipSelectorMock();
        LoyaltyProgramMember existingMember = new LoyaltyProgramMember();
        existingMember.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
        existingMember.MembershipNumber = 'WB25001234';
        memberMock.memberToReturn = existingMember;
        memberMock.membersToReturn.add(existingMember);  // Add to list for selectLoyaltyProgramMemberByAccountIds
        LoyaltyMembershipSelector.setInstance(memberMock);

        AccountSelector.setInstance(new AccountSelectorMock());

        // Create test request
        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'test@example.com', 'John', 'Doe');
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        // Verify error response - should indicate existing member with status code 503
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(503, response.statusCode, 'Status code should be 503 for existing member');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');
        System.assert(response.errors[0].contains('Existing withBanyan Member ID'), 'Error message should indicate member already exists');
    }

    @isTest
    static void testEnrollGuest_InvalidJSON() {
        // Setup mocks
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        // Create invalid JSON
        String invalidJson = '{"invalid": json}';

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(invalidJson);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        // Verify error response
        System.assertEquals(false, response.success, 'Response should indicate failure');
        System.assertEquals(500, response.statusCode, 'Should return 500 status code');
        System.assertNotEquals(0, response.errors.size(), 'Should have errors');
    }

    @isTest
    static void testEnrollGuest_WithMultipleHotels() {
        // Setup mocks
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        // Create test request
        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'test@example.com', 'John', 'Doe');
        String requestBody = JSON.serialize(testRequest);

        // Setup REST context
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);

        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        // Verify response
        // System.assertEquals(true, response.success, 'Response should be successful');
    }

    @isTest
    static void testHandleSuccess() {
        RestResponse res = new RestResponse();
        Id testId = generateFakeId(LoyaltyProgramMember.SObjectType);
        String memberNumber = 'WB25001234';

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleSuccess(res, testId, memberNumber,'');
        Test.stopTest();

        System.assertEquals(true, response.success, 'Success should be true');
        System.assertEquals(testId, response.id, 'ID should match');
        System.assertEquals(memberNumber, response.loyaltyMemberId, 'Membership number should match');
        System.assertEquals(200, response.statusCode, 'Status code should be 200');
        System.assertEquals(200, res.statusCode, 'Response status code should be 200');
        System.assertEquals(0, response.errors.size(), 'Errors should be empty');
    }

    @isTest
    static void testHandleSuccessMock() {
        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleSuccessMock();
        Test.stopTest();

        System.assertEquals(true, response.success, 'Success should be true');
        System.assertNotEquals(null, response.id, 'ID should not be null');
        System.assertEquals('MOCK000001', response.loyaltyMemberId, 'Membership number should be MOCK000001');
        System.assertEquals(0, response.errors.size(), 'Errors should be empty');
    }

    @isTest
    static void testHandleError_WithException() {
        RestResponse res = new RestResponse();
        Exception testException = new AccountUtils.CustomException('Test error');

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleError(res, testException);
        Test.stopTest();

        System.assertEquals(false, response.success, 'Success should be false');
        System.assertEquals(null, response.id, 'ID should be null');
        System.assertEquals(500, response.statusCode, 'Response status code should be 500');
        System.assertEquals(500, res.statusCode, 'REST status code should be 500');
        System.assertEquals(1, response.errors.size(), 'Should have 1 error');
        System.assertEquals('Test error', response.errors[0], 'Error message should match');
    }

    @isTest
    static void testHandleError_WithStatusCode() {
        RestResponse res = new RestResponse();
        String errorMessage = 'Custom error';

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleError(res, 501, errorMessage);
        Test.stopTest();

        System.assertEquals(false, response.success, 'Success should be false');
        System.assertEquals(501, response.statusCode, 'Response status code should be 501');
        System.assertEquals(1, response.errors.size(), 'Should have 1 error');
        System.assertEquals(errorMessage, response.errors[0], 'Error message should match');
    }

    @isTest
    static void testHandleError_WithMessage() {
        RestResponse res = new RestResponse();
        String errorMessage = 'Error message';

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleError(res, errorMessage);
        Test.stopTest();

        System.assertEquals(false, response.success, 'Success should be false');
        System.assertEquals(500, response.statusCode, 'Response status code should be 500');
        System.assertEquals(1, response.errors.size(), 'Should have 1 error');
        System.assertEquals(errorMessage, response.errors[0], 'Error message should match');
    }

    @isTest
    static void testEnrollGuest_IncludesGSTKeyInLookup() {
        // Verifies that possiblePMSIds uses registeredHotelId and includes the _GST suffix variant.
        String guestPMSID        = 'GUEST123';
        String hotelId           = 'HOTEL1';
        String registeredHotelId = 'RHOTEL1';
        String expectedBaseKey   = registeredHotelId + '_' + guestPMSID;
        String expectedGSTKey    = expectedBaseKey + '_GST';

        AccountSelectorCaptureMock captureMock = new AccountSelectorCaptureMock();
        AccountSelector.setInstance(captureMock);
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest(guestPMSID, hotelId, 'test@example.com', 'John', 'Doe', null, null, registeredHotelId);
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isNotNull(captureMock.capturedPmsIds, 'selectGuestPMSIds should have been called');
        Assert.isTrue(captureMock.capturedPmsIds.contains(expectedBaseKey), 'possiblePMSIds should contain registeredHotelId base key');
        Assert.isTrue(captureMock.capturedPmsIds.contains(expectedGSTKey), 'possiblePMSIds should contain _GST variant for renamed guests');
    }

    @isTest
    static void testEnrollGuest_MobileEnrolment_Success() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        // Build a PMS ID record with PersonMobilePhone set
        AccountSelectorMock accountMock = new AccountSelectorMock();
        String accountId = generateFakeId(Account.SObjectType);
        String contactId = generateFakeId(Contact.SObjectType);
        String pmsIdId   = generateFakeId(GuestPMSId__c.SObjectType);
        String jsonStr = '{"attributes":{"type":"GuestPMSId__c"},"Id":"' + pmsIdId + '",' +
                         '"Account__c":"' + accountId + '",' +
                         '"ChildId__c":"RHOTEL1_GUEST123",' +
                         '"Account__r":{' +
                             '"attributes":{"type":"Account"},' +
                             '"Id":"' + accountId + '",' +
                             '"PersonContactId":"' + contactId + '",' +
                             '"PersonMobilePhone":"+8615950591234"' +
                         '}}';
        accountMock.pmsIdsToReturn = new List<GuestPMSId__c>{ (GuestPMSId__c)JSON.deserialize(jsonStr, GuestPMSId__c.class) };
        AccountSelector.setInstance(accountMock);

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe', '+8615950591234', 'Mobile', 'RHOTEL1');
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        Assert.areEqual(1, logs.size(), 'Should create 1 IntegrationLog for mobile enrolment');
    }

    @isTest
    static void testEnrollGuest_MobileEnrolment_MissingMobile() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        // Mobile enrolment with blank mobile — should return 502
        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe', null, 'Mobile', 'RHOTEL1');
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.areEqual(false, response.success, 'Response should indicate failure');
        Assert.areEqual(502, response.statusCode, 'Status code should be 502 for missing mobile');
        Assert.isTrue(response.errors[0].contains('mobile number'), 'Error should mention mobile number');
    }

    // Returns a member with Contact.Email populated so the email success branch can echo it back.
    public class LoyaltyMembershipSelectorSuccessMock extends LoyaltyMembershipSelectorMock {
        public String emailToReturn;

        public override LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId) {
            String jsonMember = '{"attributes":{"type":"LoyaltyProgramMember"},"Id":"' + memberId + '","MembershipNumber":"WB25001234"' +
                (this.emailToReturn != null
                    ? ',"Contact":{"attributes":{"type":"Contact"},"Email":"' + this.emailToReturn + '"}'
                    : '') + '}';
            return (LoyaltyProgramMember)JSON.deserialize(jsonMember, LoyaltyProgramMember.class);
        }
    }

    // Forces the stub-account path (no PMS match) while delegating selectAccountById to the real
    // implementation, so the account re-query after the stub insert returns real field values
    // (PersonContactId etc.) and the enrollment DML chain can complete.
    public class AccountSelectorStubSuccessMock extends AccountSelectorTest.AccountSelectorMock {
        private AccountSelector.AccountSelectorImpl realImpl = new AccountSelector.AccountSelectorImpl();

        public override Account selectAccountById(Id accountId){
            return this.realImpl.selectAccountById(accountId);
        }
        public override List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName){
            return new List<GuestPMSId__c>();
        }
        public override List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName){
            return new List<GuestPMSId__c>();
        }
    }

    // Returns an existing member match for the mobile duplicate check (LoyaltyProgramMemberContact subquery).
    public class AccountSelectorPhoneDupeMock extends AccountSelectorTest.AccountSelectorMock {
        public override List<Contact> selectMemberByPhone(String phone) {
            String jsonContact = '{"attributes":{"type":"Contact"},"Id":"' + generateFakeId(Contact.SObjectType) + '",' +
                '"LoyaltyProgramMemberContact":{"totalSize":1,"done":true,"records":[' +
                    '{"attributes":{"type":"LoyaltyProgramMember"},"Id":"' + generateFakeId(LoyaltyProgramMember.SObjectType) + '","MembershipNumber":"WB25009999"}' +
                ']}}';
            return new List<Contact>{ (Contact)JSON.deserialize(jsonContact, Contact.class) };
        }
    }

    // Returns an existing member for the email duplicate check on the email enrolment path.
    public class LoyaltyMembershipSelectorEmailDupeMock extends LoyaltyMembershipSelectorMock {
        public override List<LoyaltyProgramMember> selectMemberByEmail(String email) {
            LoyaltyProgramMember m = new LoyaltyProgramMember();
            m.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
            m.MembershipNumber = 'WB25008888';
            return new List<LoyaltyProgramMember>{ m };
        }
    }

    // Returns a portal user with an AccountId for the duplicate-portal-user check.
    public class UserSelectorDupeMock extends UserSelectorTest.UserSelectorMock {
        public Id accountIdToReturn;

        public override List<User> selectMemberPortalGuestByEmail(Set<String> emails) {
            String jsonUser = '{"attributes":{"type":"User"},"Id":"' + generateFakeId(User.SObjectType) + '","AccountId":"' + this.accountIdToReturn + '"}';
            return new List<User>{ (User)JSON.deserialize(jsonUser, User.class) };
        }
    }

    // Helper: sets up RestContext with a serialized request body.
    private static RestResponse setRestContext(EnrollmentListener.APIRequest testRequest) {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/enrollment';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(testRequest));
        RestContext.request = req;
        RestContext.response = res;
        return res;
    }

    // Covers the 5-arg handleSuccess overload used by the mobile enrolment success branch.
    @isTest
    static void testHandleSuccess_FiveArg_MobileResponse() {
        RestResponse res = new RestResponse();
        Id testId = generateFakeId(LoyaltyProgramMember.SObjectType);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.handleSuccess(res, testId, 'WB25001234', null, '+8615950591234');
        Test.stopTest();

        Assert.isTrue(response.success, 'Success should be true');
        Assert.areEqual(testId, response.id, 'ID should match');
        Assert.areEqual('WB25001234', response.loyaltyMemberId, 'Membership number should match');
        Assert.areEqual('+8615950591234', response.mobile, 'Mobile should be echoed back');
        Assert.isNull(response.email, 'Email should be null for mobile enrolment');
        Assert.areEqual(200, response.statusCode, 'Status code should be 200');
        Assert.areEqual(0, response.errors.size(), 'Errors should be empty');
    }

    // End-to-end email enrolment success: stub account created, real enrollment DML, email echoed in response.
    @isTest
    static void testEnrollGuest_EmailEnrolment_FullSuccess() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        // Real Property so the RegisterProperty__r external-Id (Hotel_Id__c) FK on the LPM upsert resolves
        insert new Property__c(Name = 'Test Hotel', Hotel_Id__c = 'HOTEL1', PMSInstance__c = 'INSTANCE1', PMSHotelId__c = 'HOTEL1');

        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelectorSuccessMock loyaltyMock = new LoyaltyMembershipSelectorSuccessMock();
        loyaltyMock.emailToReturn = 'success.guest@example.com';
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        AccountSelector.setInstance(new AccountSelectorStubSuccessMock()); // no PMS match -> stub account path

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST777', 'HOTEL1', 'success.guest@example.com', 'Grace', 'Hopper');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isTrue(response.success, 'Email enrolment should succeed end-to-end. Errors: ' + response.errors);
        Assert.areEqual(200, response.statusCode, 'Status code should be 200');
        Assert.areEqual('success.guest@example.com', response.email, 'Email should be echoed back');
        Assert.areEqual('WB25001234', response.loyaltyMemberId, 'Membership number should be returned');

        List<LoyaltyProgramMember> members = [SELECT Id FROM LoyaltyProgramMember];
        Assert.areEqual(1, members.size(), 'Exactly one LoyaltyProgramMember should be created');
    }

    // End-to-end mobile enrolment success with no PMS match: mobile stub account created, mobile echoed in response.
    @isTest
    static void testEnrollGuest_MobileEnrolment_StubAccount_FullSuccess() {
        insert new LoyaltyProgram(Name = 'withBanyan');
        // Real Property so the RegisterProperty__r external-Id (Hotel_Id__c) FK on the LPM upsert resolves
        insert new Property__c(Name = 'Test Hotel', Hotel_Id__c = 'HOTEL1', PMSInstance__c = 'INSTANCE1', PMSHotelId__c = 'HOTEL1');

        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorSuccessMock());

        AccountSelector.setInstance(new AccountSelectorStubSuccessMock()); // no PMS match -> mobile stub account path

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST888', 'HOTEL1', null, 'Alan', 'Turing', '+8615950591234', 'Mobile', 'RHOTEL1');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isTrue(response.success, 'Mobile enrolment should succeed end-to-end. Errors: ' + response.errors);
        Assert.areEqual(200, response.statusCode, 'Status code should be 200');
        Assert.areEqual('+8615950591234', response.mobile, 'Mobile should be echoed back');

        List<Account> stubAccounts = [SELECT Id, PersonMobilePhone FROM Account WHERE FirstName = 'Alan' AND LastName = 'Turing'];
        Assert.areEqual(1, stubAccounts.size(), 'A stub Person Account should be created for the mobile enrolment');
        Assert.areEqual('+8615950591234', stubAccounts[0].PersonMobilePhone, 'Stub account should carry the mobile number');
    }

    // Blacklisted mobile number returns 505 (EmailVerificationException path).
    @isTest
    static void testEnrollGuest_MobileEnrolment_BlacklistedPhone() {
        insert new BlackList__c(Name = 'BL Phone', Category__c = 'Phone', Value__c = '+8615950591234');

        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe', '+8615950591234', 'Mobile', 'RHOTEL1');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(505, response.statusCode, 'Blacklisted mobile should return 505');
        Assert.isTrue(response.errors[0].contains('verify mobile number'), 'Error should ask to verify the mobile number');
    }

    // Mobile number shorter than 8 characters returns 504 (MissingKeyDetailsException path).
    @isTest
    static void testEnrollGuest_MobileEnrolment_InvalidLength() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe', '12345', 'Mobile', 'RHOTEL1');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(504, response.statusCode, 'Invalid mobile length should return 504');
        Assert.isTrue(response.errors[0].contains('Invalid mobile number length'), 'Error should mention invalid length');
    }

    // Duplicate mobile (existing member found by phone) returns 503 with the existing membership number.
    @isTest
    static void testEnrollGuest_MobileEnrolment_DuplicateMember() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorPhoneDupeMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe', '+8615950591234', 'Mobile', 'RHOTEL1');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(503, response.statusCode, 'Duplicate mobile should return 503');
        Assert.isTrue(response.errors[0].contains('WB25009999'), 'Error should carry the existing membership number');
    }

    // Email enrolment with a blank email returns 502 (NoContactInformationException path).
    @isTest
    static void testEnrollGuest_EmailEnrolment_MissingEmail() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', null, 'John', 'Doe');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(502, response.statusCode, 'Missing email should return 502');
    }

    // Email domain on the blacklist returns 505 (EmailVerificationException path).
    @isTest
    static void testEnrollGuest_EmailEnrolment_ProxyDomain() {
        insert new BlackList__c(Name = 'BL Domain', Category__c = 'Email Domain', Value__c = 'blocked-proxy.com');

        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'guest@blocked-proxy.com', 'John', 'Doe');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(505, response.statusCode, 'Blacklisted email domain should return 505');
        Assert.isTrue(response.errors[0].contains('verify email address'), 'Error should ask to verify the email address');
    }

    // Existing member found by email via LoyaltyMembershipSelector.selectMemberByEmail returns 503.
    @isTest
    static void testEnrollGuest_EmailEnrolment_ExistingMemberByEmail() {
        PropertySelector.setInstance(new PropertySelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorEmailDupeMock());
        AccountSelector.setInstance(new AccountSelectorMock());

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'existing@example.com', 'John', 'Doe');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(503, response.statusCode, 'Existing member by email should return 503');
        Assert.isTrue(response.errors[0].contains('WB25008888'), 'Error should carry the existing membership number');
    }

    // Duplicate portal user (no member by email, but a MemberPortalGuest user exists) returns 503.
    @isTest
    static void testEnrollGuest_EmailEnrolment_DuplicatePortalUser() {
        PropertySelector.setInstance(new PropertySelectorMock());

        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyProgramMember existingMember = new LoyaltyProgramMember();
        existingMember.Id = generateFakeId(LoyaltyProgramMember.SObjectType);
        existingMember.MembershipNumber = 'WB25007777';
        loyaltyMock.memberToReturn = existingMember; // returned by selectLoyaltyProgramMemberFromAccountId
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        AccountSelector.setInstance(new AccountSelectorMock());

        UserSelectorDupeMock userMock = new UserSelectorDupeMock();
        userMock.accountIdToReturn = generateFakeId(Account.SObjectType);
        UserSelector.setInstance(userMock);

        EnrollmentListener.APIRequest testRequest = createTestRequest('GUEST123', 'HOTEL1', 'portal.user@example.com', 'John', 'Doe');
        setRestContext(testRequest);

        Test.startTest();
        EnrollmentListener.Response response = EnrollmentListener.enrollGuest();
        Test.stopTest();

        Assert.isFalse(response.success, 'Response should indicate failure');
        Assert.areEqual(503, response.statusCode, 'Duplicate portal user should return 503');
        Assert.isTrue(response.errors[0].contains('WB25007777'), 'Error should carry the existing membership number');
    }

}
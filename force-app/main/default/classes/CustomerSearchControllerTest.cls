@isTest
public class CustomerSearchControllerTest {

    // Helper method to generate fake Ids
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    public class AccountSelectorMock extends AccountSelectorTest.AccountSelectorMock{
        public List<Contact> contactsToReturn = new List<Contact>();

        public override List<Contact> selectMemberByName(String firstName, String lastName){
            return this.contactsToReturn;
        }
        public override List<Contact> selectMemberByEmail(String email){
            return this.contactsToReturn;
        }
        public override List<Contact> selectMemberByPhone(String phone){
            return this.contactsToReturn;
        }
    }

    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock{
        public List<LoyaltyProgramMember> membersToReturn = new List<LoyaltyProgramMember>();
        public List<LoyaltyProgramMember> membersByContactToReturn = new List<LoyaltyProgramMember>();


        public override List<LoyaltyProgramMember> selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds){
            return this.membersByContactToReturn;
        }

        public override List<LoyaltyProgramMember> selectMemberByName(String firstName, String lastName){
            return this.membersToReturn;
        }
        public override List<LoyaltyProgramMember> selectMemberByEmail(String email){
            return this.membersToReturn;
        }
        public override List<LoyaltyProgramMember> selectMemberByPhone(String phone){
            return this.membersToReturn;
        }
        public override List<LoyaltyProgramMember> selectMemberByMemberId(String memberId){
            return this.membersToReturn;
        }
    }

    @isTest
    static void searchCustomers_test(){
        AccountSelector.setInstance(new AccountSelectorMock());

        Test.startTest();
        List<Account> result = CustomerSearchController.searchCustomers('mock');
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_MemberSearch_Name_WithData_test(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create mock data with JSON
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);
        Id tierMemberId = generateFakeId(LoyaltyMemberTier.SObjectType);

        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"MembershipNumber":"WB12345",' +
            '"EnrollmentDate":"2024-01-15",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '",' +
                '"Account":{' +
                    '"attributes":{"type":"Account"},' +
                    '"Id":"' + accountId + '",' +
                    '"PersonTitle":"Mr.",' +
                    '"FirstName":"John",' +
                    '"LastName":"Doe",' +
                    '"PersonEmail":"john.doe@test.com",' +
                    '"PersonMobilePhone":"+1234567890"' +
                '}' +
            '},' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + tierMemberId + '",' +
                    '"Name":"Wanderer"' +
                '}]' +
            '}' +
        '}';

        loyaltyMock.membersToReturn.add((LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class));
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Name';
        request.searchFirstName = 'John';
        request.searchLastName = 'Doe';
        request.isMemberSearch = true;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals(1, result.size(), 'Should return one member');
        System.assertEquals('WB12345', result[0].membershipNumber, 'Membership number should match');
        System.assertEquals('John', result[0].firstName, 'First name should match');
        System.assertEquals('Wanderer', result[0].tier, 'Tier should match');
    }

    @isTest
    static void searchCustomersBySearchTerm_MemberSearch_Name_NoTier_test(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create mock data without tier
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);

        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"MembershipNumber":"WB12346",' +
            '"EnrollmentDate":"2024-01-15",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '",' +
                '"Account":{' +
                    '"attributes":{"type":"Account"},' +
                    '"Id":"' + accountId + '",' +
                    '"PersonTitle":"Ms.",' +
                    '"FirstName":"Jane",' +
                    '"LastName":"Smith",' +
                    '"PersonEmail":"jane.smith@test.com",' +
                    '"PersonMobilePhone":"+9876543210"' +
                '}' +
            '}' +
        '}';

        loyaltyMock.membersToReturn.add((LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class));
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Name';
        request.searchFirstName = 'Jane';
        request.searchLastName = 'Smith';
        request.isMemberSearch = true;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertEquals(1, result.size(), 'Should return one member');
        System.assertEquals('', result[0].tier, 'Tier should be empty string when no tier exists');
    }

    @isTest
    static void searchCustomersBySearchTerm_MemberSearch_Phone_test(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Phone';
        request.searchTerm = '1234567890';
        request.isMemberSearch = true;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_MemberSearch_Email_test(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Email';
        request.searchTerm = 'test@example.com';
        request.isMemberSearch = true;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_MemberSearch_ID_test(){
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'ID';
        request.searchTerm = 'WB12345';
        request.isMemberSearch = true;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_NonMemberSearch_Name_WithMembership_test(){
        AccountSelectorMock accountMock = new AccountSelectorMock();
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create contact with account
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);

        String contactJson = '{' +
            '"attributes":{"type":"Contact"},' +
            '"Id":"' + contactId + '",' +
            '"AccountId":"' + accountId + '",' +
            '"Account":{' +
                '"attributes":{"type":"Account"},' +
                '"Id":"' + accountId + '",' +
                '"PersonTitle":"Dr.",' +
                '"FirstName":"Bob",' +
                '"LastName":"Johnson",' +
                '"PersonEmail":"bob.johnson@test.com",' +
                '"PersonMobilePhone":"+5555555555"' +
            '}' +
        '}';

        accountMock.contactsToReturn.add((Contact)JSON.deserialize(contactJson, Contact.class));

        // Create loyalty member for this contact
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id tierMemberId = generateFakeId(LoyaltyMemberTier.SObjectType);

        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"MembershipNumber":"WB99999",' +
            '"EnrollmentDate":"2024-02-01",' +
            '"ContactId":"' + contactId + '",' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + tierMemberId + '",' +
                    '"Name":"Explorer"' +
                '}]' +
            '}' +
        '}';

        loyaltyMock.membersByContactToReturn.add((LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class));

        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Name';
        request.searchFirstName = 'Bob';
        request.searchLastName = 'Johnson';
        request.isMemberSearch = false;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertEquals(1, result.size(), 'Should return one member');
        System.assertEquals('WB99999', result[0].membershipNumber, 'Membership number should be populated');
        System.assertEquals('Explorer', result[0].tier, 'Tier should be populated');
        System.assertEquals('Bob', result[0].firstName, 'First name should match');
    }

    @isTest
    static void searchCustomersBySearchTerm_NonMemberSearch_Name_NoMembership_test(){
        AccountSelectorMock accountMock = new AccountSelectorMock();
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create contact without loyalty membership
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);

        String contactJson = '{' +
            '"attributes":{"type":"Contact"},' +
            '"Id":"' + contactId + '",' +
            '"AccountId":"' + accountId + '",' +
            '"Account":{' +
                '"attributes":{"type":"Account"},' +
                '"Id":"' + accountId + '",' +
                '"PersonTitle":"Mrs.",' +
                '"FirstName":"Alice",' +
                '"LastName":"Williams",' +
                '"PersonEmail":"alice.williams@test.com",' +
                '"PersonMobilePhone":"+1111111111"' +
            '}' +
        '}';

        accountMock.contactsToReturn.add((Contact)JSON.deserialize(contactJson, Contact.class));
        // Don't add any loyalty members

        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Name';
        request.searchFirstName = 'Alice';
        request.searchLastName = 'Williams';
        request.isMemberSearch = false;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertEquals(1, result.size(), 'Should return one member');
        System.assertEquals(null, result[0].membershipNumber, 'Membership number should be null');
        System.assertEquals('Alice', result[0].firstName, 'First name should match');
    }

    @isTest
    static void searchCustomersBySearchTerm_NonMemberSearch_Phone_test(){
        AccountSelector.setInstance(new AccountSelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Phone';
        request.searchTerm = '1234567890';
        request.isMemberSearch = false;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_NonMemberSearch_Email_test(){
        AccountSelector.setInstance(new AccountSelectorMock());
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'Email';
        request.searchTerm = 'test@example.com';
        request.isMemberSearch = false;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchCustomersBySearchTerm_NonMemberSearch_ID_WithData_test(){
        AccountSelectorMock accountMock = new AccountSelectorMock();
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create member data for ID search in non-member mode
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);
        Id tierMemberId = generateFakeId(LoyaltyMemberTier.SObjectType);

        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"MembershipNumber":"WB77777",' +
            '"EnrollmentDate":"2024-03-01",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '",' +
                '"Account":{' +
                    '"attributes":{"type":"Account"},' +
                    '"Id":"' + accountId + '",' +
                    '"PersonTitle":"Prof.",' +
                    '"FirstName":"Charlie",' +
                    '"LastName":"Brown",' +
                    '"PersonEmail":"charlie.brown@test.com",' +
                    '"PersonMobilePhone":"+3333333333"' +
                '}' +
            '},' +
            '"Loyalty_Member_Tier":{' +
                '"totalSize":1,' +
                '"done":true,' +
                '"records":[{' +
                    '"attributes":{"type":"LoyaltyMemberTier"},' +
                    '"Id":"' + tierMemberId + '",' +
                    '"Name":"Voyager"' +
                '}]' +
            '}' +
        '}';

        loyaltyMock.membersToReturn.add((LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class));

        AccountSelector.setInstance(accountMock);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        CustomerSearchController.SearchRequest request = new CustomerSearchController.SearchRequest();
        request.searchField = 'ID';
        request.searchTerm = 'WB77777';
        request.isMemberSearch = false;

        Test.startTest();
        List<CustomerSearchController.Member> result = CustomerSearchController.searchCustomersBySearchTerm(request);
        Test.stopTest();

        System.assertEquals(1, result.size(), 'Should return one member');
        System.assertEquals('WB77777', result[0].membershipNumber, 'Membership number should match');
        System.assertEquals('Charlie', result[0].firstName, 'First name should match');
        System.assertEquals('Voyager', result[0].tier, 'Tier should match');
    }
}
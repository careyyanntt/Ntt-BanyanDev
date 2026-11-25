@isTest
public class SObjectUtilTest {

    @isTest
    static void testGetSObjectTypeByID_Account() {
        // Test with Account ID
        Id accountId = '001000000000000000';
        String type = SObjectUtil.getSObjectTypeByID(accountId);
        System.assertEquals('account', type, 'Should return Account SObject type');
    }

    @isTest
    static void testGetSObjectTypeByID_Contact() {
        // Test with Contact ID
        Id contactId = '003000000000000000';
        String type = SObjectUtil.getSObjectTypeByID(contactId);
        System.assertEquals('contact', type, 'Should return Contact SObject type');
    }

    @isTest
    static void testGetSObjectTypeByID_Case() {
        // Test with Case ID
        Id caseId = '500000000000000000';
        String type = SObjectUtil.getSObjectTypeByID(caseId);
        System.assertEquals('case', type, 'Should return Case SObject type');
    }

    @isTest
    static void testGetMockUpSObjectId_Account() {
        // Test mock ID generation for Account
        String mockId = SObjectUtil.getMockUpSObjectId('Account', '001');
        System.assertEquals('001000000000000001', mockId, 'Should generate correct mock Account ID');
    }

    @isTest
    static void testGetMockUpSObjectId_Contact() {
        // Test mock ID generation for Contact
        String mockId = SObjectUtil.getMockUpSObjectId('Contact', '123');
        System.assertEquals('003000000000000123', mockId, 'Should generate correct mock Contact ID');
    }

    @isTest
    static void testGetMockUpSObjectId_WithLongSuffix() {
        // Test mock ID generation with a long suffix
        String mockId = SObjectUtil.getMockUpSObjectId('Account', '999999999999999');
        System.assertEquals('001999999999999999', mockId, 'Should handle 15 digit suffix correctly');
    }

    @isTest
    static void testGetMockUpSObjectId_WithEmptySuffix() {
        // Test mock ID generation with empty suffix
        String mockId = SObjectUtil.getMockUpSObjectId('Account', '');
        System.assertEquals('001000000000000000', mockId, 'Should generate ID with all zeros when suffix is empty');
    }

    @isTest
    static void testPicklistValues_AccountType() {
        // Test getting picklist values for Account Type field
        List<SObjectUtil.PicklistOption> options = SObjectUtil.picklistValues('Account', 'Type');

        System.assertNotEquals(null, options, 'Options list should not be null');
        System.assert(options.size() > 0, 'Should return at least one picklist option');

        // Verify structure of returned options
        for (SObjectUtil.PicklistOption option : options) {
            System.assertNotEquals(null, option.label, 'Option label should not be null');
            System.assertNotEquals(null, option.value, 'Option value should not be null');
            System.assertNotEquals('', option.label, 'Option label should not be empty');
            System.assertNotEquals('', option.value, 'Option value should not be empty');
        }
    }

    @isTest
    static void testPicklistValues_CaseStatus() {
        // Test getting picklist values for Case Status field
        List<SObjectUtil.PicklistOption> options = SObjectUtil.picklistValues('Case', 'Status');

        System.assertNotEquals(null, options, 'Options list should not be null');
        System.assert(options.size() > 0, 'Should return at least one picklist option for Case Status');

        // Verify that common Case statuses exist
        Boolean foundStatus = false;
        for (SObjectUtil.PicklistOption option : options) {
            if (option.value == 'New' || option.value == 'Closed') {
                foundStatus = true;
                break;
            }
        }
        System.assert(foundStatus, 'Should contain at least one standard Case status');
    }

    @isTest
    static void testPicklistOption_Constructor() {
        // Test PicklistOption inner class constructor
        SObjectUtil.PicklistOption option = new SObjectUtil.PicklistOption('Test Label', 'Test Value');

        System.assertEquals('Test Label', option.label, 'Label should be set correctly');
        System.assertEquals('Test Value', option.value, 'Value should be set correctly');
    }

    @isTest
    static void testPicklistOption_AuraEnabled() {
        // Test that PicklistOption fields are properly annotated for Lightning components
        SObjectUtil.PicklistOption option = new SObjectUtil.PicklistOption('Test', 'test');

        // This test verifies the class can be instantiated and used
        // The @AuraEnabled annotation allows these fields to be accessed in Lightning components
        System.assertNotEquals(null, option, 'PicklistOption instance should be created');
        System.assertEquals('Test', option.label, 'Label should be accessible');
        System.assertEquals('test', option.value, 'Value should be accessible');
    }

    @isTest
    static void testSObjectTypeMapInitialization() {
        // Test that the static map is properly initialized
        System.assertNotEquals(null, SObjectUtil.sObjectTypeMapByPrefixID, 'Static map should be initialized');
        System.assert(SObjectUtil.sObjectTypeMapByPrefixID.size() > 0, 'Static map should contain SObject types');

        // Verify that common standard objects are in the map
        Boolean hasAccount = false;
        for (String sObjectType : SObjectUtil.sObjectTypeMapByPrefixID.values()) {
            if (sObjectType.toLowerCase() == 'account') {
                hasAccount = true;
                break;
            }
        }
        System.assert(hasAccount, 'Map should contain Account SObject type');
    }

    @isTest
    static void testGetObject() {
        // Create a test account
        Account testAccount = new Account(Name = 'Test Account', Industry = 'Technology');
        insert testAccount;

        Test.startTest();
        SObject result = SObjectUtil.getObject(testAccount.Id);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Should return a SObject');
        System.assertEquals(testAccount.Id, result.Id, 'Should return the correct record');
        System.assertEquals('Test Account', result.get('Name'), 'Name should be populated');
        System.assertEquals('Technology', result.get('Industry'), 'Industry should be populated');
    }

    @isTest
    static void testGetObjects() {
        // Create test accounts
        List<Account> testAccounts = new List<Account>{
            new Account(Name = 'Test Account 1', Industry = 'Technology'),
            new Account(Name = 'Test Account 2', Industry = 'Finance')
        };
        insert testAccounts;

        List<Id> accountIds = new List<Id>{testAccounts[0].Id, testAccounts[1].Id};

        Test.startTest();
        Map<Id, SObject> results = SObjectUtil.getObjects(accountIds);
        Test.stopTest();

        System.assertEquals(2, results.size(), 'Should return 2 accounts');
        System.assertNotEquals(null, results.get(testAccounts[0].Id), 'First account should be in map');
        System.assertNotEquals(null, results.get(testAccounts[1].Id), 'Second account should be in map');
        System.assertEquals('Test Account 1', results.get(testAccounts[0].Id).get('Name'), 'First account name should match');
        System.assertEquals('Test Account 2', results.get(testAccounts[1].Id).get('Name'), 'Second account name should match');
    }

    @isTest
    static void testGetObjects_EmptyList() {
        Test.startTest();
        Map<Id, SObject> results = SObjectUtil.getObjects(new List<Id>());
        Test.stopTest();

        System.assertNotEquals(null, results, 'Should return a map even for empty list');
        System.assertEquals(0, results.size(), 'Map should be empty');
    }

    @isTest
    static void testGetObjects_NullList() {
        Test.startTest();
        Map<Id, SObject> results = SObjectUtil.getObjects(null);
        Test.stopTest();

        System.assertNotEquals(null, results, 'Should return a map even for null list');
        System.assertEquals(0, results.size(), 'Map should be empty');
    }

    @isTest
    static void testGetObjectByName() {
        // Create a test account
        Account testAccount = new Account(Name = 'Test Account', Industry = 'Technology');
        insert testAccount;

        Test.startTest();
        SObject result = SObjectUtil.getObjectByName('Account', 'Test Account');
        Test.stopTest();

        System.assertNotEquals(null, result, 'Should return a SObject');
        System.assertEquals(testAccount.Id, result.Id, 'Should return the correct record');
        System.assertEquals('Test Account', result.get('Name'), 'Name should match');
    }

    @isTest
    static void testGetObjectsByName() {
        // Create test accounts
        List<Account> testAccounts = new List<Account>{
            new Account(Name = 'Test Account 1', Industry = 'Technology'),
            new Account(Name = 'Test Account 2', Industry = 'Finance')
        };
        insert testAccounts;

        List<String> accountNames = new List<String>{'Test Account 1', 'Test Account 2'};

        Test.startTest();
        Map<String, SObject> results = SObjectUtil.getObjectsByName('Account', accountNames);
        Test.stopTest();

        System.assertEquals(2, results.size(), 'Should return 2 accounts');
        System.assertNotEquals(null, results.get('Test Account 1'), 'First account should be in map');
        System.assertNotEquals(null, results.get('Test Account 2'), 'Second account should be in map');
        System.assertEquals('Technology', results.get('Test Account 1').get('Industry'), 'First account industry should match');
        System.assertEquals('Finance', results.get('Test Account 2').get('Industry'), 'Second account industry should match');
    }

    @isTest
    static void testGetObjectsByName_NullObjectName() {
        Test.startTest();
        Map<String, SObject> results = SObjectUtil.getObjectsByName(null, new List<String>{'Test'});
        Test.stopTest();

        System.assertNotEquals(null, results, 'Should return a map even for null object name');
        System.assertEquals(0, results.size(), 'Map should be empty');
    }

    @isTest
    static void testGetObjectsByName_EmptyList() {
        Test.startTest();
        Map<String, SObject> results = SObjectUtil.getObjectsByName('Account', new List<String>());
        Test.stopTest();

        System.assertNotEquals(null, results, 'Should return a map even for empty list');
        System.assertEquals(0, results.size(), 'Map should be empty');
    }

    @isTest
    static void testGetObjectsByName_NullList() {
        Test.startTest();
        Map<String, SObject> results = SObjectUtil.getObjectsByName('Account', null);
        Test.stopTest();

        System.assertNotEquals(null, results, 'Should return a map even for null list');
        System.assertEquals(0, results.size(), 'Map should be empty');
    }

    @isTest
    static void testGetFieldNamesForObject_Account() {
        Test.startTest();
        List<String> fieldNames = SObjectUtil.getFieldNamesForObject('Account');
        Test.stopTest();

        System.assertNotEquals(null, fieldNames, 'Should return a list of field names');
        System.assert(fieldNames.size() > 0, 'Should return at least one field name');
        
        // Verify common Account fields are present
        System.assert(fieldNames.contains('Id'), 'Should contain Id field');
        System.assert(fieldNames.contains('Name'), 'Should contain Name field');
        System.assert(fieldNames.contains('Industry'), 'Should contain Industry field');
    }

    @isTest
    static void testGetFieldNamesForObject_Contact() {
        Test.startTest();
        List<String> fieldNames = SObjectUtil.getFieldNamesForObject('Contact');
        Test.stopTest();

        System.assertNotEquals(null, fieldNames, 'Should return a list of field names');
        System.assert(fieldNames.size() > 0, 'Should return at least one field name');
        
        // Verify common Contact fields are present
        System.assert(fieldNames.contains('Id'), 'Should contain Id field');
        System.assert(fieldNames.contains('FirstName'), 'Should contain FirstName field');
        System.assert(fieldNames.contains('LastName'), 'Should contain LastName field');
    }

    @isTest
    static void testGetFieldNamesForObject_InvalidObject() {
        Test.startTest();
        List<String> fieldNames = SObjectUtil.getFieldNamesForObject('InvalidObjectName');
        Test.stopTest();

        System.assertNotEquals(null, fieldNames, 'Should return a list even for invalid object');
        System.assertEquals(0, fieldNames.size(), 'Should return empty list for invalid object');
    }
}
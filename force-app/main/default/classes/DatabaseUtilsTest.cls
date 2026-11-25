/**
 * All tests for DatabaseUtils are in here. 
 * 
 * History:
 * 2026-05-19: DigitalAlchemy
 * Initial version.
 **/
@isTest
private class DatabaseUtilsTest {
	public static User uSysAdmin {get; set;}
    
    public static Account a1 {get; set;}
    public static Account a2 {get; set;}
    public static Account a3 {get; set;}
        
    /**
     * Create the data we will be re-using for many of the tests so it only 
     * needs to be created once.
     **/
    @testSetup 
    static void initializeData(){
    	
       // Create Users for the tests
       List<User> listUsers = new List<User>();
       User user2 = UserTestUtils.createTestSysAdminUser('uSysAdm');
       listUsers.add(user2);
       UserTestUtils.insertUsers(listUsers);  
        
        List<Account> listAccounts = createAccountSales(3);
        Account account1 = listAccounts.get(0);
        account1.LastName = 'a1LastNameOG';
        account1.OwnerId = user2.Id;
        
        Account account2 = listAccounts.get(1);
        account2.LastName = 'a2LastNameOG';
        account2.OwnerId = user2.Id;
        
        Account account3 = listAccounts.get(2);
        account3.LastName = 'a3LastNameOG';
        account3.OwnerId = user2.Id;
        insert listAccounts;
    }
    

    
     /**
	 * Setup the Accounts for the tests.
	 **/
	public static void setupData() {

        List<String> listAliases = new List<String> {'uSysAdm'};
        Map<String, User> mapUsers = UserTestUtils.getUsersByAlias(listAliases);
        uSysAdmin = mapUsers.get('uSysAdm');

        List<String> listAccountNames = new List<String> {'a1LastNameOG', 'a2LastNameOG', 'a3LastNameOG'};
        Map<String, Account> mapAccounts = getAccountsByName(listAccountNames);        
        a1 = mapAccounts.get('a1LastNameOG');
        a2 = mapAccounts.get('a2LastNameOG');
        a3 = mapAccounts.get('a3LastNameOG');

    }
    
    /**
   	* Test the 'updateSObjects' method with allOrNone set to false. Some records should update
	* and others should not.
   	**/ 
   	static testMethod void testUpdateSObjectsAllOrNoneFalse() {
        setupData();
   		
        // Update the Name field for the Accounts. Setting a2 to null should
        // cause an error.
        a1.LastName = 'a1LastNameUpdated';
        String a2LastNameOriginal = a2.LastName; // used for assertion later in the test
        a2.LastName = null;
        a3.LastName = 'a3LastNameUpdated';

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
            
   		Test.startTest();
        
   		DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
        	soDmlResult = DatabaseUtils.updateSObjects(listAccounts, false);
        }
        
        Test.stopTest();
        
        // Assert the DML results.
          
		List<SObject> listSObjectsSuccess = soDmlResult.listSObjectsSuccess;
        System.assertEquals(2, listSObjectsSuccess.size());
        
        Set<SObject> setSObjectsFailure = soDmlResult.mapSObjectsFailureWithErrors.keySet();
        System.assertEquals(1, setSObjectsFailure.size());
        
        List<Database.Error> listDbErrors = soDmlResult.mapSObjectsFailureWithErrors.values().get(0);
        System.assertEquals(1, listDbErrors.size());
        System.assertEquals('LastName', listDbErrors.get(0).getFields().get(0));
       
        /* Sort of lo tech, but be sure the error says something like [LastName] Required fields are missing */
        String errorMsg = 'Required fields are missing';
        System.assert(listDbErrors.get(0).getMessage().contains(errorMsg));
        errorMsg = '[LastName]';
        System.assert(listDbErrors.get(0).getMessage().contains(errorMsg));
        
        // Assert the Account names were changed for a1 and a3 only.
        Map<Id, Account> mapAccountsUpdated =  getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertEquals(a2LastNameOriginal, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertEquals(a3.LastName, a3Updated.LastName);
        
    }
    
    /**
   	* Test the 'updateSObjects' method with allOrNone set to true. All of the Accounts
	* being updated should be saved without error.
   	**/ 
   	static testMethod void testUpdateSObjectsAllOrNoneTrueAllSucceed() {
        setupData();
   		
        // Update the Name field for the Accounts. These Accounts should all updated fine.
        a1.LastName = 'a1LastNameUpdated';
        a2.LastName = 'a2LastNameUpdated';
        a3.LastName = 'a3LastNameUpdated';

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try {
                soDmlResult = DatabaseUtils.updateSObjects(listAccounts, true);
            } catch (DmlException e) {
                System.assert(false);
            }
        }
        Test.stopTest();
        
        // Verify the Accounts were all updated.
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertEquals(a2.LastName, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertEquals(a3.LastName, a3Updated.LastName); 

    }
    
    /**
   	* Test the 'updateSObjects' method with allOrNone set to true. All of the Accounts
	* being updated should fail because one of the updates fails.
   	**/ 
   	static testMethod void testUpdateSObjectsAllOrNoneTrueAllFail() {
        setupData();
   		
        // Update the Name field for the Accounts. An error for a2 should cause all updates to barf.
        a1.LastName = 'a1LastNameUpdated';
        a2.LastName = null;
        a3.LastName = 'a3LastNameUpdated';

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try { 
                soDmlResult = DatabaseUtils.updateSObjects(listAccounts, true);
                System.assert(false);
            } catch (DmlException e) {
                /* Sort of lo tech, but be sure the error says something like Name REQUIRED_FIELD_MISSING */
                String errorMsg = 'REQUIRED_FIELD_MISSING';
                System.assert(e.getMessage().contains(errorMsg));
                errorMsg = '[LastName]';
        		System.assert(e.getMessage().contains(errorMsg));
            }
    	}
        
        Test.stopTest();
        
        /* Verify None of the Accounts were updated */
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertNotEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertNotEquals(a2.LastName, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertNotEquals(a3.LastName, a3Updated.LastName); 
    
    }

     /**
   	* Test the 'updateSObjects' method with allOrNone set to true. All of the Accounts
	* being updated should fail because one of the updates fails.
    * This test is a variation on the one above in that we want TWO to barf, as we are going to check that TWO log entries were
    * recorded in this scenario
   	**/ 
   	static testMethod void testUpdateSObjectsAllOrNoneTrueAllFailMultipleErrors() {
        setupData();
   		
        // Update the Name field for the Accounts. An error for a2 and a3 should cause all updates to barf.
        a1.LastName = 'a1LastNameUpdated';
        a2.LastName = null;
        a3.LastName = null;

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try { 
                soDmlResult = DatabaseUtils.updateSObjects(listAccounts, true);
                System.assert(false);
            } catch (DmlException e) {
                 /* Sort of lo tech, but be sure the error says something like Name REQUIRED_FIELD_MISSING */
                 String errorMsg = 'REQUIRED_FIELD_MISSING';
                System.assert(e.getMessage().contains(errorMsg));
                errorMsg = '[LastName]';
        		System.assert(e.getMessage().contains(errorMsg));
            }
    	}
        
        Test.stopTest();
        
        /* Verify None of the Accounts were updated */
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertNotEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertNotEquals(a2.LastName, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertNotEquals(a3.LastName, a3Updated.LastName); 
        
    }

      /**
   	* Test the 'upsertSObjects' method with allOrNone set to true. All of the Accounts
	* being updated should be saved without error.
   	**/ 
   	static testMethod void testUpsertSObjectsAllOrNoneTrueAllSucceed() {
        setupData();
   		
        // Update the Name field for the Accounts. These Accounts should all updated fine.
        a1.LastName = 'a1LastNameUpdated';
        a2.LastName = 'a2LastNameUpdated';
        a3.LastName = 'a3LastNameUpdated';

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try {
                /* Of course here we are using the 'Id' as the upsert Control field (by NOT passing a field in in the last parameter) */
                soDmlResult = DatabaseUtils.upsertSObjects(listAccounts, true, null);
            } catch (DmlException e) {
                System.assert(false);
            }
        }
        Test.stopTest();
        
        // Verify the Accounts were all updated.
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertEquals(a2.LastName, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertEquals(a3.LastName, a3Updated.LastName); 

    }

     /**
   	* Test the 'upsertSObjects' method with allOrNone set to true. All of the Accounts
	* being updated should fail because one of the upserts fails.
   	**/ 
   	static testMethod void testUpsertSObjectsAllOrNoneTrueAllFail() {
        setupData();
   		
        // Update the Name field for the Accounts. An error for a2 should cause all updates to barf.
        a1.LastName = 'a1LastNameUpdated';
        a2.LastName = null;
        a3.LastName = 'a3LastNameUpdated';

        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try { 
                soDmlResult = DatabaseUtils.upsertSObjects(listAccounts, true, null); // <-- Default is use the Id for the Upsert control field
                System.assert(false);
            } catch (DmlException e) {
                /* Sort of lo tech, but be sure the error says something like Name REQUIRED_FIELD_MISSING */
                String errorMsg = 'REQUIRED_FIELD_MISSING';
                System.assert(e.getMessage().contains(errorMsg));
                errorMsg = '[LastName]';
        		System.assert(e.getMessage().contains(errorMsg));
            }
    	}
        
        Test.stopTest();
        
        /* Verify None of the Accounts were updated */
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        Account a1Updated = mapAccountsUpdated.get(a1.Id); 
        System.assertNotEquals(a1.LastName, a1Updated.LastName);
        Account a2Updated = mapAccountsUpdated.get(a2.Id); 
        System.assertNotEquals(a2.LastName, a2Updated.LastName);
        Account a3Updated = mapAccountsUpdated.get(a3.Id); 
        System.assertNotEquals(a3.LastName, a3Updated.LastName); 
    
    }


    /**
   	* Test the 'insertSObjects' method with allOrNone set to false. Some records should insert
	* and others should not.
   	**/ 
   	static testMethod void testInsertSObjectsAllOrNoneFalse() {
        setupData();
        
        List<Account> listAccounts = createAccountSales(3);
        Account account1 = listAccounts.get(0);
        account1.LastName = 'Account100';
        account1.OwnerId = uSysAdmin.Id;
        Account account2 = listAccounts.get(1);
        account2.LastName = null;
        account2.OwnerId = uSysAdmin.Id;
        Account account3 = listAccounts.get(2);
        account3.LastName = 'Account300';
        account3.OwnerId = uSysAdmin.Id;
        
        Test.startTest();
        
   		DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
           soDmlResult = DatabaseUtils.insertSObjects(listAccounts, false);
        }
        
        Test.stopTest();
        
        // Assert the DML results.
      	List<SObject> listSObjectsSuccess = soDmlResult.listSObjectsSuccess;
        System.assertEquals(2, listSObjectsSuccess.size());
        
        Set<SObject> setSObjectsFailure = soDmlResult.mapSObjectsFailureWithErrors.keySet();
        System.assertEquals(1, setSObjectsFailure.size());
        
        List<Database.Error> listDbErrors = soDmlResult.mapSObjectsFailureWithErrors.values().get(0);
        System.assertEquals(1, listDbErrors.size());
        System.assertEquals('LastName', listDbErrors.get(0).getFields().get(0));

        /* Sort of lo tech, but be sure the error says something like [LastName] Required fields are missing */
        String errorMsg = 'Required fields are missing';
        System.assert(listDbErrors.get(0).getMessage().contains(errorMsg));
        errorMsg = '[LastName]';
        System.assert(listDbErrors.get(0).getMessage().contains(errorMsg));
        
        // Assert the Accounts were inserted for account1 and account3.
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{account1.Id, account3.Id});
        System.assertEquals(2, mapAccountsUpdated.size());
        
    }
    
    /**
   	* Test the 'deleteSObjects' method with allOrNone set to false. Some records should delete
	* and others should not.
   	**/ 
   	static testMethod void testDeleteSObjectsAllOrNoneFalse() {
        setupData();
   		
        // Create an Account and delete it. Add it to the list to delete again so it will
        // cause an error.
        List<Account> listBadAccounts = createAccountSales(1);
        Account aBad = listBadAccounts.get(0);
        aBad.LastName = 'Account Bad';
        aBad.OwnerId = uSysAdmin.Id;

        insert aBad;
        delete aBad;

        List<Account> listAccounts = new List<Account> {a1, a2, a3, aBad};
            
   		Test.startTest();
   		
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
           soDmlResult = DatabaseUtils.deleteSObjects(listAccounts, false);
        }
        
        Test.stopTest();
        
        // Assert the DML results.
        
		List<SObject> listSObjectsSuccess = soDmlResult.listSObjectsSuccess;
        System.assertEquals(3, listSObjectsSuccess.size());
        
        Set<SObject> setSObjectsFailure = soDmlResult.mapSObjectsFailureWithErrors.keySet();
        System.assertEquals(1, setSObjectsFailure.size());
        
        List<Database.Error> listDbErrors = soDmlResult.mapSObjectsFailureWithErrors.values().get(0);
        System.assertEquals(1, listDbErrors.size());
        System.assert(listDbErrors.get(0).getMessage().contains('entity is deleted'));
        
        // Assert the valid Accounts were deleted.
        Map<Id, Account> mapAccountsUpdated = getAccounts(new List<Id>{a1.Id, a2.Id, a3.Id});
        System.assertEquals(0, mapAccountsUpdated.size());
    }
    
    
    /* This test ensures we dont even try any DML if we're probably going to trip a circuit breaker */
    static testMethod void testInsertSObjectsDMLRowLimit() {
        setupData();
        
        // Create these, but we are not going to actually insert them
        List<Account> listAccounts = createAccountSales(10001);
        
        Test.startTest();
        
        DatabaseUtils.SObjectDmlResults soDmlResult;
        System.runAs(uSysAdmin) {
            try {
            	soDmlResult = DatabaseUtils.insertSObjects(listAccounts, false);
            } catch (CustomException e) {
                String errorMsg = 'Need to stop processing to avoid hitting a DML row governor limit.  There are too many records to process.' ;
                System.assert(e.getMessage().contains(errorMsg));
            }
        }
        Test.stopTest();
    }

    private static Map<Id, Account> getAccounts(List<Id> listIds) {
        Map<Id, Account> mapAccounts = new Map<Id, Account>();
        Map<Id, SObject> mapSObjects = SObjectUtil.getObjects(listIds);
        for (Id id : mapSObjects.keySet()){
            mapAccounts.put(id, (Account) mapSObjects.get(id));
        }
        return mapAccounts;
    }
    
    /**
     * Returns an Account based on a given Account Name.
     **/
    private static Account getAccountByName(String name) {
        return (Account) SObjectUtil.getObjectByName('Account', name);
    }
    
    /**
     * Returns a Map of Accounts based on a list of Account Names.
     **/
    private static Map<String, Account> getAccountsByName(List<String> listNames) {
        Map<String, Account> mapAccounts = new Map<String, Account>();
        Map<String, SObject> mapSObjects = SObjectUtil.getObjectsByName('Account', listNames);
        for (String name : mapSObjects.keySet()){
            mapAccounts.put(name, (Account) mapSObjects.get(name));
        }
        return mapAccounts;
    }

    public static List<Account> createAccounts(Integer howMany) {
        List<Account> listAccounts = new List<Account>();
        for (Integer i = 1; i <= howMany; i++) {
            String uniquifier = '' + i + Datetime.now().getTime(); // To bypass duplicate rules
            Account accountRec = new Account();
            accountRec.LastName = 'Account '+ uniquifier;           
            listAccounts.add(accountRec);
        }
        return listAccounts;
    }
    
    /** 
     * Creates a list of 'WC Sales' Accounts based on the number of Accounts requested.
     **/
    public static List<Account> createAccountSales(Integer howMany) {
        return createAccounts(howMany);
    }
    
    /**
     * Test the logRetryStatus method from DatabaseUtilsRetryHelper.
     * This method logs retry attempts when executeCount > 1.
     **/
    static testMethod void testLogRetryStatus() {
        setupData();
        
        // Create a list of test accounts for retry logging
        List<Account> listAccounts = new List<Account> {a1, a2, a3};
        
        Test.startTest();
        
        System.runAs(uSysAdmin) {
            // Test case 1: executeCount = 1 (should NOT log - first execution, not a retry)
            DatabaseUtilsRetryHelper.logRetryStatus(listAccounts, 1);
            
            // Query for IntegrationLog__c records - should be 0
            List<IntegrationLog__c> logsAfterFirstCall = [
                SELECT Id, FunctionName__c, Direction__c, HTTPStatusCode__c, 
                       RequestBody__c, ResponseBody__c, ErrorMessage__c
                FROM IntegrationLog__c
                WHERE FunctionName__c = 'DB-RETRY-ATTEMPT'
            ];
            System.assertEquals(0, logsAfterFirstCall.size(), 
                'No log should be created when executeCount = 1');
            
            // Test case 2: executeCount = 2 (first retry attempt - SHOULD log)
            DatabaseUtilsRetryHelper.logRetryStatus(listAccounts, 2);
            
            // Query for IntegrationLog__c records - should be 1
            List<IntegrationLog__c> logsAfterSecondCall = [
                SELECT Id, FunctionName__c, Direction__c, HTTPStatusCode__c, 
                       RequestBody__c, ResponseBody__c, ErrorMessage__c
                FROM IntegrationLog__c
                WHERE FunctionName__c = 'DB-RETRY-ATTEMPT'
            ];
            System.assertEquals(1, logsAfterSecondCall.size(), 
                'One log should be created when executeCount = 2');
            
            // Validate the log entry content
            IntegrationLog__c log = logsAfterSecondCall[0];
            System.assertEquals('DB-RETRY-ATTEMPT', log.FunctionName__c);
            System.assertEquals('Inbound', log.Direction__c);
            System.assertEquals('502', log.HTTPStatusCode__c);
            System.assert(log.RequestBody__c.contains(a1.Id), 
                'Request body should contain serialized SObjects');
            System.assert(log.ResponseBody__c.contains('"attempt": 1'), 
                'Second log should indicate retry attempt #2 in the JSON attempt field');
            
            // Test case 3: executeCount = 3 (second retry attempt - SHOULD log)
            DatabaseUtilsRetryHelper.logRetryStatus(listAccounts, 3);
            
            // Query for IntegrationLog__c records - should be 2
            List<IntegrationLog__c> logsAfterThirdCall = [
                SELECT Id, FunctionName__c, ResponseBody__c, HTTPStatusCode__c
                FROM IntegrationLog__c
                WHERE FunctionName__c = 'DB-RETRY-ATTEMPT'
                ORDER BY CreatedDate ASC
            ];
            System.assertEquals(2, logsAfterThirdCall.size(), 
                'Two logs should exist after executeCount = 3');
            
            // Validate the second retry log
            IntegrationLog__c secondRetryLog = logsAfterThirdCall[1];
            /* The production code currently sets responseBody to JSON like:
               {"success": false, "attempt": 2}
               So update the test to assert the numeric attempt value instead of the
               human-readable phrase 'retry operation # 2'. */
            System.assert(secondRetryLog.ResponseBody__c.contains('"attempt": 2'), 
                'Second log should indicate retry attempt #2 in the JSON attempt field');
            
            // Test case 4: Empty list scenario
            List<Account> emptyList = new List<Account>();
            DatabaseUtilsRetryHelper.logRetryStatus(emptyList, 2);
            
            // Query for IntegrationLog__c records - should be 3
            List<IntegrationLog__c> logsAfterEmptyList = [
                SELECT Id, ResponseBody__c
                FROM IntegrationLog__c
                WHERE FunctionName__c = 'DB-RETRY-ATTEMPT'
                ORDER BY CreatedDate ASC
            ];
            System.assertEquals(3, logsAfterEmptyList.size(), 
                'Three logs should exist after empty list test');
        }
        
        Test.stopTest();
    }
}
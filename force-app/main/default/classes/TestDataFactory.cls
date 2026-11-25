/**
 * @description Test data factory for creating test records across test classes.
 * Provides standardized methods for creating common SObjects with sensible defaults.
 * All create methods support field overrides via the second parameter.
 * 
 * @author Generated via Agentforce
 * @date 2026-04-21
 */
@isTest
public class TestDataFactory {
    
    /**
     * Creates Person Accounts for testing
     * @param numAccounts Number of accounts to create
     * @param doInsert Whether to insert records immediately
     * @return List of created Account records
     */
    public static List<Account> createPersonAccounts(Integer numAccounts, Boolean doInsert) {
        return createPersonAccounts(numAccounts, doInsert, null);
    }
    
    /**
     * Creates Person Accounts with field overrides
     * @param numAccounts Number of accounts to create
     * @param doInsert Whether to insert records immediately
     * @param fieldOverrides Map of field API names to values for overriding defaults
     * @return List of created Account records
     */
    public static List<Account> createPersonAccounts(Integer numAccounts, Boolean doInsert, Map<String, Object> fieldOverrides) {
        List<Account> accounts = new List<Account>();
        
        for (Integer i = 0; i < numAccounts; i++) {
            Account acc = new Account(
                FirstName = 'TestFirst' + i,
                LastName = 'TestLast' + i,
                PersonEmail = 'test' + i + '@example.com',
                PersonMobilePhone = '+123456789' + String.valueOf(i).leftPad(2, '0')
            );
            
            // Apply field overrides if provided
            if (fieldOverrides != null) {
                for (String fieldName : fieldOverrides.keySet()) {
                    acc.put(fieldName, fieldOverrides.get(fieldName));
                }
            }
            
            accounts.add(acc);
        }
        
        if (doInsert && !accounts.isEmpty()) {
            insert accounts;
        }
        
        return accounts;
    }
    
    /**
     * Creates BlackList__c records for testing
     * @param category The category value (e.g., 'Email Domain', 'Email', 'Phone')
     * @param values List of values to blacklist
     * @param doInsert Whether to insert records immediately
     * @return List of created BlackList__c records
     */
    public static List<BlackList__c> createBlackListRecords(String category, List<String> values, Boolean doInsert) {
        List<BlackList__c> blacklists = new List<BlackList__c>();
        
        for (String value : values) {
            BlackList__c bl = new BlackList__c(
                Category__c = category,
                Value__c = value
            );
            blacklists.add(bl);
        }
        
        if (doInsert && !blacklists.isEmpty()) {
            insert blacklists;
        }
        
        return blacklists;
    }
    
    /**
     * Creates Contact records (used for Person Account testing)
     * @param accountIds Set of Account IDs to associate contacts with
     * @param doInsert Whether to insert records immediately
     * @return List of created Contact records
     */
    public static List<Contact> createContacts(Set<Id> accountIds, Boolean doInsert) {
        List<Contact> contacts = new List<Contact>();
        Integer i = 0;
        
        for (Id accId : accountIds) {
            Contact con = new Contact(
                AccountId = accId,
                FirstName = 'ContactFirst' + i,
                LastName = 'ContactLast' + i,
                Email = 'contact' + i + '@example.com'
            );
            contacts.add(con);
            i++;
        }
        
        if (doInsert && !contacts.isEmpty()) {
            insert contacts;
        }
        
        return contacts;
    }
}
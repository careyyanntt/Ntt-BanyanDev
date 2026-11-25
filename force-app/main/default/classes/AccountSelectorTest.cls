/**
 * Test coverage for AccountSelector and the shared AccountSelectorMock used across suites.
 *
 * History:
 * 2026-07-15: DigitalAlchemy
 * Added history block. Guest-matching rework (Weber 2026-07-15): mock + coverage for
 * selectMemberAccount, selectMemberByFullNameAndPhone, selectContactPointPhoneWithFullName;
 * added CreatedDate-DESC tie-break regression test for selectNonMemberAccount.
 */
@isTest
public class AccountSelectorTest {
    public virtual class AccountSelectorMock implements AccountSelector.IAccountSelector{
        public virtual List<Account> searchCustomer(String searchTerm){
            return new List<Account>{
                new Account( FirstName = 'mock', LastName = 'Mock' )
            };
        }

        public virtual Account selectAccountById(Id accountId){
            return new Account( FirstName = 'mock', LastName = 'Mock' );
        }
        public virtual Account selectAccountByContactId(Id contactId){
            return null;
        }
        public virtual List<Account> selectAccountByIds(Set<Id> accounts){
            return new List<Account>{
                new Account( Id='001000000000000001', FirstName = 'mock', LastName = 'Mock' )
            };
        }
        public virtual List<Contact>  selectMemberByName(String firstName, String lastName){
            return new List<Contact>();
        }
        public virtual List<Contact>  selectMemberByEmail(String email){
            return new List<Contact>();
        }
        public virtual List<Contact>  selectMemberByPhone(String phone){
            return new List<Contact>();
        }
        public virtual List<GuestPMSId__c> selectGuestPMSIds(Id accountId){
            return new List<GuestPMSId__c>();
        }
        public virtual List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds){
            return new List<GuestPMSId__c>();
        }
        public virtual List<ContactPointEmail> selectContactPointEmail(Set<String> emails){
            return new List<ContactPointEmail>();
        }
        public virtual List<ContactPointPhone> selectContactPointPhone(Set<String> phones){
            return new List<ContactPointPhone>();
        }
        public virtual List<Account> selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean memberSearch){
            return new List<Account>();
        }
        public virtual List<Account> selectNonMemberAccount(Set<Id> accountIds){
            return new List<Account>();
        }
        public virtual List<Account> selectMemberAccount(Set<Id> accountIds){
            return new List<Account>();
        }
        public virtual List<Account> selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones){
            return new List<Account>();
        }
        public virtual List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> pmsIds){
            return new List<GuestPMSId__c>();
        }
        public virtual List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName){
            return new List<GuestPMSId__c>();
        }
        public virtual List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName){
            return new List<GuestPMSId__c>();
        }
        public virtual List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName){
            return new List<ContactPointEmail>();
        }
        public virtual List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName){
            return new List<ContactPointPhone>();
        }
        public virtual List<ContactPointPhone> selectContactPointPhoneWithFullName(Set<String> phones, String firstName, String lastName){
            return new List<ContactPointPhone>();
        }
        public virtual List<Account> selectMemberByMembershipNumber(String memberNumber){
            return new List<Account>();
        }
        public virtual Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> e) { return new Map<String, List<Account>>(); }
        public virtual Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> e, Boolean useFullFieldSet) { return new Map<String, List<Account>>(); }
        public virtual void lockAccountForUpdate(Id accountId) {}
    }

    @isTest 
    static void searchCustomer_test(){
        AccountSelector.searchCustomer('mock');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.searchCustomer('mock');
    }
    @isTest 
    static void selectAccountById_test(){
        // Create a test account to get a valid ID
        Account testAccount = new Account(FirstName = 'Test', LastName = 'User');
        insert testAccount;
        
        AccountSelector.selectAccountById(testAccount.Id);

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectAccountById(testAccount.Id);
    }
    @isTest
    static void selectAccountByIds_test(){
        // Create a test account to get a valid ID
        Account testAccount = new Account(FirstName = 'Test', LastName = 'User');
        insert testAccount;
        
        AccountSelector.selectAccountByIds(new Set<Id>{testAccount.Id});

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectAccountByIds(new Set<Id>{testAccount.Id});
    }
    @isTest
    static void selectAccountByContactId_test(){
        Account testAccount = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'select.by.contact@example.com'
        );
        insert testAccount;
        Contact testContact = [SELECT Id FROM Contact WHERE AccountId = :testAccount.Id LIMIT 1];

        Account result = AccountSelector.selectAccountByContactId(testContact.Id);
        Assert.isNotNull(result, 'A Person Account exists for this Contact and must be found');
        Assert.areEqual(testAccount.Id, result.Id);

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectAccountByContactId(testContact.Id);
    }
    @isTest
    static void selectAccountByContactId_NullContactId_ReturnsNull(){
        Account result = AccountSelector.selectAccountByContactId(null);
        Assert.isNull(result, 'A null contactId must return null, not throw or query');
    }
    @isTest
    static void selectAccountByContactId_NoMatch_ReturnsNull(){
        Account result = AccountSelector.selectAccountByContactId('003000000000000AAA');
        Assert.isNull(result, 'A Contact with no matching Person Account must return null');
    }
    @isTest
    static void selectMemberByName_test(){
        AccountSelector.selectMemberByName('', '');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberByName('', '');
    }
    @isTest
    static void selectMemberByEmail_test(){
        AccountSelector.selectMemberByEmail('');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberByEmail('');
    }
    @isTest
    static void selectMemberByPhone_test(){
        AccountSelector.selectMemberByPhone('');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberByPhone('');
    }
    @isTest
    static void selectGuestPMSIdsByAccountId_test(){
        AccountSelector.selectGuestPMSIds((Id)null);

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectGuestPMSIds((Id)null);
    }
    @isTest
    static void selectGuestPMSIdsByPmsIds_test(){
        AccountSelector.selectGuestPMSIds(new Set<String>());

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectGuestPMSIds(new Set<String>());
    }
    @isTest
    static void selectContactPointEmail_test(){
        AccountSelector.selectContactPointEmail(new Set<String>());

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectContactPointEmail(new Set<String>());
    }
    @isTest
    static void selectContactPointPhone_test(){
        AccountSelector.selectContactPointPhone(new Set<String>());

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectContactPointPhone(new Set<String>());
    }
    @isTest
    static void selectPersonAccountByFullNameAndEmail_test(){
        AccountSelector.selectPersonAccountByFullNameAndEmail('John', 'Doe', 'john@example.com', false);

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectPersonAccountByFullNameAndEmail('John', 'Doe', 'john@example.com', true);
    }
    @isTest
    static void selectNonMemberGuestPMSIds_test(){
        AccountSelector.selectNonMemberGuestPMSIds(new Set<String>{'HOTEL1_GUEST123'});

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectNonMemberGuestPMSIds(new Set<String>{'HOTEL1_GUEST123'});
    }
    @isTest
    static void selectGuestPMSIdsByPmsIdsAndEmailAndName_test(){
        AccountSelector.selectGuestPMSIds(new Set<String>{'HOTEL1_GUEST123'}, 'test@example.com', 'John', 'Doe');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectGuestPMSIds(new Set<String>{'HOTEL1_GUEST123'}, 'test@example.com', 'John', 'Doe');
    }
    @isTest
    static void selectContactPointEmailWithFirstName_test(){
        AccountSelector.selectContactPointEmailWithFirstName(new Set<String>{'test@example.com'}, 'John');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectContactPointEmailWithFirstName(new Set<String>{'test@example.com'}, 'John');
    }
    @isTest
    static void selectContactPointPhoneWithLastName_test(){
        AccountSelector.selectContactPointPhoneWithLastName(new Set<String>{'+1234567890'}, 'Doe');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectContactPointPhoneWithLastName(new Set<String>{'+1234567890'}, 'Doe');
    }
    @isTest
    static void selectGuestPMSIdsByPhone_test(){
        // Test real impl first to cover AccountSelectorImpl.selectGuestPMSIdsByPhone
        AccountSelector.selectGuestPMSIdsByPhone(new Set<String>{'RHOTEL1_GUEST123'}, '+8615950591234', 'John', 'Doe');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectGuestPMSIdsByPhone(new Set<String>{'RHOTEL1_GUEST123'}, '+8615950591234', 'John', 'Doe');
    }

    @isTest
    static void selectNonMemberAccount_test(){
        // Empty set — SOQL executes and returns no rows; verifies impl branch is reachable
        AccountSelector.selectNonMemberAccount(new Set<Id>());

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectNonMemberAccount(new Set<Id>());
    }

    @isTest
    static void selectMemberByMembershipNumber_test(){
        AccountSelector.selectMemberByMembershipNumber('WB-99999');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberByMembershipNumber('WB-99999');
    }

    @isTest
    static void selectPersonAccountsByEmails_test(){
        // Empty set hits early-return branch
        AccountSelector.selectPersonAccountsByEmails(new Set<String>());
        // Non-empty set exercises the SOQL path
        AccountSelector.selectPersonAccountsByEmails(new Set<String>{'nobody@example.com'});

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectPersonAccountsByEmails(new Set<String>{'nobody@example.com'});
    }

    // Regression for the 2026-07-22 duplicate-member bug (docs/rca/visa-batch-duplicate-
    // member-multi-account-rca.md): a guest with multiple Person Accounts sharing an email
    // must get ALL of them back, not have one silently dropped by a collapsing map.
    @isTest
    static void selectPersonAccountsByEmails_MultipleAccountsSameEmail_ReturnsAll(){
        Id personAccountRTId = Schema.SObjectType.Account
            .getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId();
        String email = 'shared.email@example.com';
        insert new List<Account>{
            new Account(RecordTypeId = personAccountRTId, FirstName = 'Guest', LastName = 'One', PersonEmail = email),
            new Account(RecordTypeId = personAccountRTId, FirstName = 'Guest', LastName = 'Two', PersonEmail = email)
        };

        Map<String, List<Account>> result = AccountSelector.selectPersonAccountsByEmails(new Set<String>{email});

        Assert.isTrue(result.containsKey(email.toLowerCase()), 'Result should be keyed by lowercased email');
        Assert.areEqual(2, result.get(email.toLowerCase()).size(),
            'Both Person Accounts sharing the email must be returned, not collapsed to one');
    }

    @isTest
    static void lockAccountForUpdate_test(){
        Account testAccount = new Account(FirstName = 'Lock', LastName = 'Test');
        insert testAccount;

        AccountSelector.lockAccountForUpdate(testAccount.Id);

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.lockAccountForUpdate(testAccount.Id);
    }

    @isTest
    static void selectMemberAccount_test(){
        AccountSelector.selectMemberAccount(new Set<Id>());

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberAccount(new Set<Id>());
    }

    @isTest
    static void selectMemberByFullNameAndPhone_test(){
        AccountSelector.selectMemberByFullNameAndPhone('John', 'Doe', new Set<String>{'+1234567890'});

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectMemberByFullNameAndPhone('John', 'Doe', new Set<String>{'+1234567890'});
    }

    @isTest
    static void selectContactPointPhoneWithFullName_test(){
        AccountSelector.selectContactPointPhoneWithFullName(new Set<String>{'+1234567890'}, 'John', 'Doe');

        AccountSelector.setInstance(new AccountSelectorMock());
        AccountSelector.selectContactPointPhoneWithFullName(new Set<String>{'+1234567890'}, 'John', 'Doe');
    }

    // Tie-break rule (Weber 2026-07-15): multiple non-member matches resolve to the most
    // recently CREATED account, not the most recently modified one.
    @isTest
    static void selectNonMemberAccount_ordersByCreatedDateDesc_test(){
        Account olderAccount = new Account(FirstName = 'Tie', LastName = 'Break');
        Account newerAccount = new Account(FirstName = 'Tie', LastName = 'Break');
        insert new List<Account>{olderAccount, newerAccount};
        Test.setCreatedDate(olderAccount.Id, DateTime.now().addDays(-30));
        Test.setCreatedDate(newerAccount.Id, DateTime.now().addDays(-1));

        // Touch the OLDER account last so LastModifiedDate ordering would return it first —
        // proves the query orders by CreatedDate, not LastModifiedDate.
        olderAccount.Description = 'modified last';
        update olderAccount;

        List<Account> results = AccountSelector.selectNonMemberAccount(
            new Set<Id>{olderAccount.Id, newerAccount.Id}
        );

        Assert.areEqual(2, results.size(), 'Both non-member accounts should be returned');
        Assert.areEqual(newerAccount.Id, results[0].Id,
            'Most recently CREATED account must be first even when the older one was modified more recently');
    }
}
@isTest
public class AccountTriggerHandlerTest {

    @isTest
    static void testAfterUpdate_TierCalculation_StayChange() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        // Create test account
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'Member',
            PersonEmail = 'tiercalc@example.com',
            Number_of_Stays__c = 5,
            Spend_Amount__c = 1000
        );
        insert testAccount;

        // Reload to get PersonContactId
        testAccount = [SELECT Id, PersonContactId, Number_of_Stays__c, Spend_Amount__c
                      FROM Account WHERE Id = :testAccount.Id];


        Test.startTest();
        // Update account with changed stay count
        testAccount.Number_of_Stays__c = 10;
        update testAccount;
        Test.stopTest();

        // Verify account was updated
        Account updatedAccount = [SELECT Number_of_Stays__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(10, updatedAccount.Number_of_Stays__c, 'Number of stays should be updated');
    }

    @isTest
    static void testAfterUpdate_TierCalculation_SpendChange() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        // Create test account
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'Spender',
            PersonEmail = 'spender@example.com',
            Number_of_Stays__c = 5,
            Spend_Amount__c = 1000
        );
        insert testAccount;

        testAccount = [SELECT Id, PersonContactId FROM Account WHERE Id = :testAccount.Id];

        // Create minimal loyalty setup
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id,
            ContactId = testAccount.PersonContactId,
            MembershipNumber = 'WB25TEST002',
            EnrollmentDate = System.Today(), 
            MemberStatus = 'Not Activate'
        );
        insert member;

        Test.startTest();
        // Update account with changed spend amount
        testAccount.Spend_Amount__c = 5000;
        update testAccount;
        Test.stopTest();

        // Verify account was updated
        Account updatedAccount = [SELECT Spend_Amount__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(5000, updatedAccount.Spend_Amount__c, 'Spend amount should be updated');
    }

    @isTest
    static void testAfterUpdate_TierCalculation_Disabled() {
        // Disable tier calculation
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'Disabled',
            PersonEmail = 'disabled@example.com',
            Number_of_Stays__c = 5
        );
        insert testAccount;

        Test.startTest();
        testAccount.Number_of_Stays__c = 10;
        update testAccount;
        Test.stopTest();

        // Verify update succeeded even with tier calculation disabled
        Account updatedAccount = [SELECT Number_of_Stays__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(10, updatedAccount.Number_of_Stays__c, 'Update should succeed');

        // Reset flag
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = true;
    }

    @isTest
    static void testAfterUpdate_VoucherCreation_StayIncrease() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'Voucher',
            PersonEmail = 'voucher@example.com',
            Number_of_Stays__c = 5,
            Spend_Amount__c = 1000
        );
        insert testAccount;

        testAccount = [SELECT Id, PersonContactId FROM Account WHERE Id = :testAccount.Id];

        // Create loyalty program and member
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id,
            ContactId = testAccount.PersonContactId,
            MembershipNumber = 'WB25TEST003',
            EnrollmentDate = System.Today(), 
            MemberStatus = 'Not Activate'
        );
        insert member;

        Test.startTest();
        testAccount.Number_of_Stays__c = 8;
        update testAccount;
        Test.stopTest();

        // Verify account was updated
        Account updatedAccount = [SELECT Number_of_Stays__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(8, updatedAccount.Number_of_Stays__c, 'Stays should be updated');
    }

    @isTest
    static void testAfterUpdate_VoucherCreation_Disabled() {
        // Disable voucher creation
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'NoVoucher',
            PersonEmail = 'novoucher@example.com',
            Number_of_Stays__c = 5
        );
        insert testAccount;

        Test.startTest();
        testAccount.Number_of_Stays__c = 8;
        update testAccount;
        Test.stopTest();

        // Verify update succeeded
        Account updatedAccount = [SELECT Number_of_Stays__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(8, updatedAccount.Number_of_Stays__c, 'Update should succeed');

        // Reset flag
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = true;
    }

    @isTest
    static void testAfterUpdate_SyncBackToPMS_EmailChange() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'PMSSync',
            PersonEmail = 'pmssync@example.com',
            WithBanyanMembershipNumber__c = 'WB25TEST004'
        );
        insert testAccount;

        Test.startTest();
        // Update email - should trigger PMS sync
        testAccount.PersonEmail = 'newemail@example.com';
        update testAccount;
        Test.stopTest();

        // Verify email was updated
        Account updatedAccount = [SELECT PersonEmail FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals('newemail@example.com', updatedAccount.PersonEmail, 'Email should be updated');
    }

    @isTest
    static void testAfterUpdate_SyncBackToPMS_PhoneChange() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'PhoneSync',
            PersonEmail = 'phonesync@example.com',
            PersonMobilePhone = '+1234567890',
            WithBanyanMembershipNumber__c = 'WB25TEST005'
        );
        insert testAccount;

        Test.startTest();
        testAccount.PersonMobilePhone = '+9876543210';
        update testAccount;
        Test.stopTest();

        // Verify phone was updated
        Account updatedAccount = [SELECT PersonMobilePhone FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals('+9876543210', updatedAccount.PersonMobilePhone, 'Phone should be updated');
    }

    @isTest
    static void testAfterUpdate_SyncBackToPMS_MembershipChange() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'MemberSync',
            PersonEmail = 'membersync@example.com'
        );
        insert testAccount;

        Test.startTest();
        // Add membership number
        testAccount.WithBanyanMembershipNumber__c = 'WB25TEST006';
        update testAccount;
        Test.stopTest();

        // Verify membership was updated
        Account updatedAccount = [SELECT WithBanyanMembershipNumber__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals('WB25TEST006', updatedAccount.WithBanyanMembershipNumber__c,
            'Membership number should be updated');
    }

    @isTest
    static void testAfterUpdate_SyncBackToPMS_Disabled() {
        // Disable PMS sync
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'NoSync',
            PersonEmail = 'nosync@example.com',
            WithBanyanMembershipNumber__c = 'WB25TEST007'
        );
        insert testAccount;

        Test.startTest();
        testAccount.PersonEmail = 'updated@example.com';
        update testAccount;
        Test.stopTest();

        // Verify update succeeded
        Account updatedAccount = [SELECT PersonEmail FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals('updated@example.com', updatedAccount.PersonEmail, 'Update should succeed');

        // Reset flag
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = true;
    }

    @isTest
    static void testAfterUpdate_SyncBackToPMS_NoMembership() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'NoMember',
            PersonEmail = 'nomember@example.com'
        );
        insert testAccount;

        Test.startTest();
        // Update email but no membership number - should not sync to PMS
        testAccount.PersonEmail = 'newaddress@example.com';
        update testAccount;
        Test.stopTest();

        // Verify update succeeded
        Account updatedAccount = [SELECT PersonEmail FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals('newaddress@example.com', updatedAccount.PersonEmail, 'Update should succeed');
    }

    @isTest
    static void testAfterUpdate_MultipleRecords_NoSync() {
        // Disable other trigger actions
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = false;

        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 3; i++) {
            accounts.add(new Account(
                FirstName = 'Test' + i,
                LastName = 'Bulk',
                PersonEmail = 'bulk' + i + '@example.com',
                WithBanyanMembershipNumber__c = 'WB25BULK00' + i
            ));
        }
        insert accounts;

        Test.startTest();
        // Bulk update - should not trigger PMS sync (only works for single record)
        for (Account acc : accounts) {
            acc.PersonEmail = 'updated' + acc.FirstName + '@example.com';
        }
        update accounts;
        Test.stopTest();

        // Verify all were updated
        List<Account> updatedAccounts = [SELECT PersonEmail FROM Account WHERE Id IN :accounts];
        System.assertEquals(3, updatedAccounts.size(), 'All accounts should be updated');
    }

    @isTest
    static void testAfterUpdate_AllTriggersEnabled() {
        // Enable all triggers
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS = true;

        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'AllTriggers',
            PersonEmail = 'alltriggers@example.com',
            Number_of_Stays__c = 5
        );
        insert testAccount;

        Test.startTest();
        testAccount.Number_of_Stays__c = 10;
        update testAccount;
        Test.stopTest();

        // Verify update succeeded with all triggers enabled
        Account updatedAccount = [SELECT Number_of_Stays__c FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(10, updatedAccount.Number_of_Stays__c, 'Update should succeed with all triggers enabled');
    }

    // ========== beforeInsert/beforeUpdate: Contact email-quality (IsOTAAddress__pc etc.) ==========
    // DigitalAlchemy 2026-08-13 -- added while building the Contact email-quality / Marketing
    // Cloud sync-gate fields. Lives here (not a Contact trigger) because ContactTrigger does not
    // fire for Person Account Contacts in this org — confirmed empirically.

    @isTest
    static void testBeforeInsert_EmailQuality_StampsOTAFlag() {
        TestDataFactory.createBlackListRecords('Email Domain', new List<String>{'booking.com'}, true);
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality = true;

        Test.startTest();
        Account testAccount = new Account(FirstName = 'Test', LastName = 'OTA', PersonEmail = 'guest@booking.com');
        insert testAccount;
        Test.stopTest();

        Account result = [SELECT IsOTAAddress__pc, Sync_To_MC__pc FROM Account WHERE Id = :testAccount.Id];
        Assert.isTrue(result.IsOTAAddress__pc, 'booking.com is a configured BlackList__c Email Domain');
        Assert.isFalse(result.Sync_To_MC__pc, 'OTA address should exclude the Account from MC sync');
    }

    @isTest
    static void testBeforeUpdate_EmailQuality_ReEvaluatesOnEmailChange() {
        TestDataFactory.createBlackListRecords('Email Domain', new List<String>{'booking.com'}, true);
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality = true;

        Account testAccount = new Account(FirstName = 'Test', LastName = 'Reeval', PersonEmail = 'clean@example.com');
        insert testAccount;

        Test.startTest();
        testAccount.PersonEmail = 'guest@booking.com';
        update testAccount;
        Test.stopTest();

        Account result = [SELECT IsOTAAddress__pc, Sync_To_MC__pc FROM Account WHERE Id = :testAccount.Id];
        Assert.isTrue(result.IsOTAAddress__pc, 'Updating to an OTA domain should re-evaluate IsOTAAddress__pc on update');
        Assert.isFalse(result.Sync_To_MC__pc, 'Updated OTA address should exclude the Account from MC sync');
    }

    @isTest
    static void testBeforeInsert_EmailQuality_SkippedWhenDisabled() {
        TestDataFactory.createBlackListRecords('Email Domain', new List<String>{'booking.com'}, true);
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality = false;

        Test.startTest();
        Account testAccount = new Account(FirstName = 'Test', LastName = 'Disabled', PersonEmail = 'guest@booking.com');
        insert testAccount;
        Test.stopTest();

        Account result = [SELECT IsOTAAddress__pc FROM Account WHERE Id = :testAccount.Id];
        Assert.isFalse(result.IsOTAAddress__pc, 'With isRunEmailQuality disabled, the field should stay at its default even for an OTA domain');

        // Reset flag
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality = true;
    }

    @isTest
    static void testDuplicateFlag_SecondAccountSharesEmail_SurvivesAndDemotesFirst() {
        TriggerActivation.getInstance().isRunTrigger = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRun = true;
        TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality = true;

        Account first = new Account(FirstName = 'First', LastName = 'Dup', PersonEmail = 'sharedaccount@example.com');
        insert first;

        Test.startTest();
        Account second = new Account(FirstName = 'Second', LastName = 'Dup', PersonEmail = 'sharedaccount@example.com');
        insert second;
        Test.stopTest();

        // The first Account was correctly non-duplicate at its own insert, but it isn't part of
        // the second insert's Trigger.new — this verifies the real, end-to-end demotion DML
        // (ContactEmailQualityService, via a direct Contact update) actually fires and commits.
        List<Account> results = [SELECT LastName, Duplicate_Flag__pc, Sync_To_MC__pc FROM Account WHERE PersonEmail = 'sharedaccount@example.com' ORDER BY CreatedDate ASC];
        Assert.areEqual(2, results.size(), 'Both Accounts sharing the email should exist');
        Assert.isTrue(results[0].Duplicate_Flag__pc, 'The first (now superseded) Account should be demoted once a later duplicate exists');
        Assert.isFalse(results[0].Sync_To_MC__pc, 'The demoted Account should be excluded from MC sync');
        Assert.isFalse(results[1].Duplicate_Flag__pc, 'The most recently created Account should survive as non-duplicate');
        Assert.isTrue(results[1].Sync_To_MC__pc, 'The surviving Account should remain sync-eligible');
    }
}
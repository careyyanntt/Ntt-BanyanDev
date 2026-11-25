@isTest
public class TriggerActivationTest {

    @TestSetup
    static void setupTestData() {
        // Create custom settings for all tests
        TriggerActivation__c config = new TriggerActivation__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            isRunTrigger__c = true,
            AccountTrigger__c = true,
            AccountTrigger_isRunWithBanyanTierCal__c = true,
            AccountTrigger_isRunSyncBackToPMS__c = true,
            AccountTrigger_isRunCreateVoucher__c = true,
            ReservationTrigger__c = true,
            ReservationTrigger_isRunStampPostSurvey__c = true
        );
        insert config;
    }

    // ========== Singleton Pattern Tests ==========

    @isTest
    static void testGetInstance_ReturnsSingletonInstance() {
        Test.startTest();
        TriggerActivation instance1 = TriggerActivation.getInstance();
        TriggerActivation instance2 = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertNotEquals(null, instance1, 'getInstance should return a non-null instance');
        System.assertEquals(instance1, instance2, 'getInstance should return the same instance');
    }

    @isTest
    static void testSetInstance_AllowsMockInjection() {
        TriggerActivation mockInstance = new TriggerActivation();
        mockInstance.isRunTrigger = false;

        Test.startTest();
        TriggerActivation.setInstance(mockInstance);
        TriggerActivation retrievedInstance = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertEquals(mockInstance, retrievedInstance, 'setInstance should allow mock injection');
        System.assertEquals(false, retrievedInstance.isRunTrigger, 'Mock instance properties should be accessible');
    }

    // ========== Main Trigger Activation Tests ==========

    @isTest
    static void testIsRunTrigger_LoadsFromCustomSettings() {
        Test.startTest();
        TriggerActivation instance = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertEquals(true, instance.isRunTrigger, 'isRunTrigger should load from custom settings');
    }

    @isTest
    static void testIsRunTrigger_CanBeModified() {
        TriggerActivation instance = TriggerActivation.getInstance();

        Test.startTest();
        instance.isRunTrigger = false;
        Test.stopTest();

        System.assertEquals(false, instance.isRunTrigger, 'isRunTrigger should be modifiable');
    }
    // ========== AccountTrigger Tests ==========

    @isTest
    static void testAccountTrigger_InitializesWithDefaultValues() {
        Test.startTest();
        TriggerActivation instance = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertNotEquals(null, instance.ACCOUNT_TRIGGER, 'ACCOUNT_TRIGGER should be initialized');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRun, 'isRun should be true by default');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation,
            'isRunWithBanyanTierCalculation should be true by default');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRunSyncBackToPMS,
            'isRunSyncBackToPMS should be true by default');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRunCreateVoucher,
            'isRunCreateVoucher should be true by default');
        Assert.isTrue(instance.ACCOUNT_TRIGGER.isRunEmailQuality,
            'isRunEmailQuality should be true by default');
    }


    @isTest
    static void testAccountTrigger_FlagsAreIndependentlyModifiable() {
        TriggerActivation instance = TriggerActivation.getInstance();

        Test.startTest();
        instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        instance.ACCOUNT_TRIGGER.isRunSyncBackToPMS = true;
        instance.ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        Test.stopTest();

        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation,
            'Each flag should be independently modifiable');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRunSyncBackToPMS,
            'Each flag should be independently modifiable');
        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRunCreateVoucher,
            'Each flag should be independently modifiable');
    }

    @isTest
    static void testAccountTrigger_EmptyConstructor() {
        Test.startTest();
        TriggerActivation.AccountTrigger accountTrigger = new TriggerActivation.AccountTrigger();
        Test.stopTest();

        System.assertNotEquals(null, accountTrigger, 'Empty constructor should create instance');
        System.assertEquals(true, accountTrigger.isRun, 'Default value should be true');
        System.assertEquals(true, accountTrigger.isRunWithBanyanTierCalculation, 'Default value should be true');
        System.assertEquals(true, accountTrigger.isRunSyncBackToPMS, 'Default value should be true');
        System.assertEquals(true, accountTrigger.isRunCreateVoucher, 'Default value should be true');
    }

    // ========== ReservationTrigger Tests ==========

    @isTest
    static void testReservationTrigger_InitializesWithDefaultValues() {
        Test.startTest();
        TriggerActivation instance = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertNotEquals(null, instance.RESERVATION_TRIGGER, 'RESERVATION_TRIGGER should be initialized');
        System.assertEquals(true, instance.RESERVATION_TRIGGER.isRun, 'isRun should be true by default');
        System.assertEquals(true, instance.RESERVATION_TRIGGER.isRunStampPostSurveyURL,
            'isRunStampPostSurveyURL should be true by default');
    }


    @isTest
    static void testReservationTrigger_FlagsCanBeModified() {
        TriggerActivation instance = TriggerActivation.getInstance();

        Test.startTest();
        instance.RESERVATION_TRIGGER.isRunStampPostSurveyURL = false;
        Test.stopTest();

        System.assertEquals(false, instance.RESERVATION_TRIGGER.isRunStampPostSurveyURL,
            'isRunStampPostSurveyURL should be modifiable');
    }

    @isTest
    static void testReservationTrigger_EmptyConstructor() {
        Test.startTest();
        TriggerActivation.ReservationTrigger reservationTrigger = new TriggerActivation.ReservationTrigger();
        Test.stopTest();

        System.assertNotEquals(null, reservationTrigger, 'Empty constructor should create instance');
        System.assertEquals(true, reservationTrigger.isRun, 'Default value should be true');
        System.assertEquals(true, reservationTrigger.isRunStampPostSurveyURL, 'Default value should be true');
    }

    // ========== Integration Tests ==========

    @isTest
    static void testUsageInTestContext_DisablingTriggersForDataSetup() {
        // Common test pattern: disable triggers during data setup
        TriggerActivation instance = TriggerActivation.getInstance();
        instance.isRunTrigger = false;
        instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;

        Test.startTest();
        Account testAccount = new Account(
            FirstName = 'Test',
            LastName = 'User',
            PersonEmail = 'test@example.com'
        );
        insert testAccount;
        Test.stopTest();

        List<Account> accounts = [SELECT Id FROM Account WHERE Id = :testAccount.Id];
        System.assertEquals(1, accounts.size(), 'Account should be created successfully');

        // Verify flags are still disabled as set
        System.assertEquals(false, instance.isRunTrigger, 'Flag should remain disabled');
        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation,
            'Flag should remain disabled');
    }

    @isTest
    static void testMultipleTriggerTypes_IndependentControl() {
        TriggerActivation instance = TriggerActivation.getInstance();

        Test.startTest();
        instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation = false;
        instance.ACCOUNT_TRIGGER.isRunSyncBackToPMS = true;
        instance.ACCOUNT_TRIGGER.isRunCreateVoucher = false;
        instance.RESERVATION_TRIGGER.isRunStampPostSurveyURL = false;
        Test.stopTest();

        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation,
            'Account trigger flags should be independently controllable');
        System.assertEquals(true, instance.ACCOUNT_TRIGGER.isRunSyncBackToPMS,
            'Account trigger flags should be independently controllable');
        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRunCreateVoucher,
            'Account trigger flags should be independently controllable');
        System.assertEquals(false, instance.RESERVATION_TRIGGER.isRunStampPostSurveyURL,
            'Reservation trigger flags should be independently controllable');
    }

    // ========== AccountTrigger.isRunEmailQuality Tests ==========

    @isTest
    static void testAccountTrigger_IsRunEmailQuality_DefaultsTrue() {
        Test.startTest();
        TriggerActivation instance = TriggerActivation.getInstance();
        Test.stopTest();

        Assert.isTrue(instance.ACCOUNT_TRIGGER.isRunEmailQuality, 'isRunEmailQuality should be true by default');
    }

    @isTest
    static void testAccountTrigger_IsRunEmailQuality_IndependentlyModifiable() {
        TriggerActivation instance = TriggerActivation.getInstance();

        Test.startTest();
        instance.ACCOUNT_TRIGGER.isRunEmailQuality = false;
        Test.stopTest();

        Assert.isFalse(instance.ACCOUNT_TRIGGER.isRunEmailQuality, 'isRunEmailQuality should be modifiable independently of isRun');
        Assert.isTrue(instance.ACCOUNT_TRIGGER.isRun, 'isRun should remain unaffected');
    }

    @isTest
    static void testMockInstance_OverridesDefaultBehavior() {
        // Create a mock instance with custom values
        TriggerActivation mockInstance = new TriggerActivation();
        mockInstance.isRunTrigger = false;
        mockInstance.ACCOUNT_TRIGGER.isRun = false;
        mockInstance.RESERVATION_TRIGGER.isRun = false;

        Test.startTest();
        TriggerActivation.setInstance(mockInstance);
        TriggerActivation instance = TriggerActivation.getInstance();
        Test.stopTest();

        System.assertEquals(false, instance.isRunTrigger, 'Mock instance should override default');
        System.assertEquals(false, instance.ACCOUNT_TRIGGER.isRun, 'Mock instance should override default');
        System.assertEquals(false, instance.RESERVATION_TRIGGER.isRun, 'Mock instance should override default');
    }
}
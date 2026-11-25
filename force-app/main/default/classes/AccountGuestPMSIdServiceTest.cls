/**
 * AccountGuestPMSIdServiceTest
 *
 * Purpose:
 *   Unit tests for AccountGuestPMSIdService covering creation and upsert logic
 *   for GuestPMSId__c records, primary flag assignment, combine/unify id construction,
 *   and handling of null or missing input.
 *
 * Coverage:
 * - upsertGuestPMSId: guest vs member behavior (ChildId suffix), primary flag logic,
 *   handling existing records, withRollback true/false paths, and null input guards.
 *
 * Notes:
 * - Tests use TestDataFactory to create person accounts and verify DB state after upserts.
 * 
 * History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version.
 * 
 */
@IsTest
private class AccountGuestPMSIdServiceTest {

    // ─── Test Setup ──────────────────────────────────────────────────────

    @TestSetup
    static void setupTestData() {
        List<Account> accounts = TestDataFactory.createPersonAccounts(1, true);
    }

    // ─── GuestPMSId Upsert Tests ─────────────────────────────────────────

    /** Insert a primary GuestPMSId for a guest when no existing PMS IDs exist. */
    @IsTest
    static void shouldUpsertPMSId_WhenValidInputProvidedForGuest() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> inserted = [
            SELECT Id, Account__c, ChildId__c, CombineId__c, UnifyId__c, 
                   isPrimary__c, ParentId__c
            FROM GuestPMSId__c
            WHERE Account__c = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert 1 GuestPMSId record');
        Assert.areEqual(accountId, inserted[0].Account__c, 'Account__c should match accountId');
        Assert.isTrue(inserted[0].isPrimary__c, 'Should be primary when no existing PMS IDs');
        Assert.isTrue(
            inserted[0].ChildId__c.endsWith('_GST'), 
            'ChildId should end with _GST for guest accounts'
        );
        Assert.areEqual('HOTEL123_GUEST456', inserted[0].ParentId__c, 
            'ParentId should be hotel_guest combination');
    }

    /** Insert a primary GuestPMSId for a member when no existing PMS IDs exist. */
    @IsTest
    static void shouldUpsertPMSId_WhenValidInputProvidedForMember() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'MEMBER456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            false, // isGuest - this is a member
            accountId,
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> inserted = [
            SELECT Id, Account__c, ChildId__c, CombineId__c, isPrimary__c, ParentId__c
            FROM GuestPMSId__c
            WHERE Account__c = :accountId
        ];
        Assert.areEqual(1, inserted.size(), 'Should insert 1 GuestPMSId record');
        Assert.isTrue(inserted[0].isPrimary__c, 'Should be primary when no existing PMS IDs');
        Assert.isFalse(
            inserted[0].ChildId__c.endsWith('_GST'), 
            'ChildId should NOT end with _GST for member accounts'
        );
        Assert.areEqual('HOTEL123_MEMBER456', inserted[0].ParentId__c, 
            'ParentId should be hotel_member combination');
    }

    /** New GuestPMSId should be non-primary when an existing primary PMS ID exists. */
    @IsTest
    static void shouldSetNotPrimary_WhenExistingPMSIdsPresent() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        
        // Create existing primary PMS ID
        GuestPMSId__c existingPmsId = new GuestPMSId__c(
            Account__c = accountId,
            ChildId__c = 'HOTEL123_GUEST789',
            CombineId__c = 'HOTEL123_GUEST789HOTEL123_GUEST789',
            UnifyId__c = 'HOTEL123_GUEST789HOTEL123_GUEST789',
            ParentId__c = 'HOTEL123_GUEST789',
            isPrimary__c = true
        );
        insert existingPmsId;

        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>{existingPmsId};

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> allPmsIds = [
            SELECT Id, isPrimary__c, ParentId__c, ChildId__c
            FROM GuestPMSId__c
            WHERE Account__c = :accountId
            ORDER BY CreatedDate
        ];
        Assert.areEqual(2, allPmsIds.size(), 'Should have 2 GuestPMSId records');
        Assert.isTrue(allPmsIds[0].isPrimary__c, 'First record should remain primary');
        Assert.isFalse(allPmsIds[1].isPrimary__c, 'New record should NOT be primary');
        Assert.areEqual(
            allPmsIds[0].ParentId__c, 
            allPmsIds[1].ParentId__c, 
            'Both records should share the same ParentId'
        );
    }

    /** Do not insert GuestPMSId when accountId is null. */
    @IsTest
    static void shouldNotUpsert_WhenNullAccountId() {
        // Given
        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            null, // null accountId
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [SELECT Id FROM GuestPMSId__c];
        Assert.areEqual(0, records.size(), 'Should not insert any records for null accountId');
    }

    /** Do not insert GuestPMSId when request parameter is null. */
    @IsTest
    static void shouldNotUpsert_WhenNullRequest() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            null, // null request
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [SELECT Id FROM GuestPMSId__c];
        Assert.areEqual(0, records.size(), 'Should not insert any records for null request');
    }

    /** Do not insert GuestPMSId when request.customer is null. */
    @IsTest
    static void shouldNotUpsert_WhenNullCustomerInRequest() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        request.customer = null;
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [SELECT Id FROM GuestPMSId__c];
        Assert.areEqual(0, records.size(), 'Should not insert any records when customer is null');
    }

    /** Do not insert GuestPMSId when customer.Guest_Id_PMS__c is null. */
    @IsTest
    static void shouldNotUpsert_WhenNullGuestIdPMS() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        // Use Account SObject for customer to match AccountListener.AccountRequest.customer type
        Account acc = new Account();
        acc.hotel_Id__pc = 'HOTEL123';
        acc.Guest_Id_PMS__c = null; // null PMS ID
        request.customer = acc;
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true // withRollback
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [SELECT Id FROM GuestPMSId__c];
        Assert.areEqual(0, records.size(), 'Should not insert any records when Guest_Id_PMS is null');
    }

    /** Upsert should match and update existing record when withRollback = true. */
    @IsTest
    static void shouldHandleUpdate_WhenExistingRecordWithRollback() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        
        // Create initial PMS ID
        GuestPMSId__c existingPmsId = new GuestPMSId__c(
            Account__c = accountId,
            ChildId__c = 'HOTEL123_GUEST456_GST',
            CombineId__c = 'HOTEL123_GUEST456HOTEL123_GUEST456_GST',
            UnifyId__c = 'HOTEL123_GUEST456HOTEL123_GUEST456_GST',
            ParentId__c = 'HOTEL123_GUEST456',
            isPrimary__c = true
        );
        insert existingPmsId;

        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true // withRollback - new record scenario
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [
            SELECT Id, CombineId__c 
            FROM GuestPMSId__c 
            WHERE Account__c = :accountId
        ];
        Assert.areEqual(1, records.size(), 'Should have 1 record (upsert matched existing)');
        Assert.areEqual(
            'HOTEL123_GUEST456HOTEL123_GUEST456_GST', 
            records[0].CombineId__c, 
            'CombineId should match'
        );
    }

    /** Upsert should match and update existing record when withRollback = false. */
    @IsTest
    static void shouldHandleUpdate_WhenExistingRecordWithoutRollback() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        
        // Create initial PMS ID
        GuestPMSId__c existingPmsId = new GuestPMSId__c(
            Account__c = accountId,
            ChildId__c = 'HOTEL123_GUEST456_GST',
            CombineId__c = 'HOTEL123_GUEST456HOTEL123_GUEST456_GST',
            UnifyId__c = 'HOTEL123_GUEST456HOTEL123_GUEST456_GST',
            ParentId__c = 'HOTEL123_GUEST456',
            isPrimary__c = true
        );
        insert existingPmsId;

        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            false // withRollback - existing record scenario
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> records = [
            SELECT Id, CombineId__c 
            FROM GuestPMSId__c 
            WHERE Account__c = :accountId
        ];
        Assert.areEqual(1, records.size(), 'Should have 1 record (upsert matched existing)');
        Assert.areEqual(
            'HOTEL123_GUEST456HOTEL123_GUEST456_GST', 
            records[0].CombineId__c, 
            'CombineId should match'
        );
    }

    /** Construct correct CombineId/UnifyId/ChildId/ParentId for guest accounts. */
    @IsTest
    static void shouldConstructCorrectCombineId_WhenGuest() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'GUEST456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            true, // isGuest
            accountId,
            existingPmsIds,
            request,
            true
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> inserted = [
            SELECT CombineId__c, UnifyId__c, ChildId__c, ParentId__c
            FROM GuestPMSId__c
            WHERE Account__c = :accountId
        ];
        String expectedKey = 'HOTEL123_GUEST456';
        String expectedChildId = expectedKey + '_GST';
        String expectedCombineId = expectedKey + expectedChildId;
        
        Assert.areEqual(expectedCombineId, inserted[0].CombineId__c, 
            'CombineId should be key + childId');
        Assert.areEqual(expectedCombineId, inserted[0].UnifyId__c, 
            'UnifyId should match CombineId');
        Assert.areEqual(expectedChildId, inserted[0].ChildId__c, 
            'ChildId should be key + _GST');
        Assert.areEqual(expectedKey, inserted[0].ParentId__c, 
            'ParentId should be the base key');
    }

    /** Construct correct CombineId/UnifyId/ChildId/ParentId for member accounts. */
    @IsTest
    static void shouldConstructCorrectCombineId_WhenMember() {
        // Given
        List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        Id accountId = accounts[0].Id;
        AccountListener.AccountRequest request = buildTestRequest('HOTEL123', 'MEMBER456');
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();

        // When
        Test.startTest();
        AccountGuestPMSIdService.upsertGuestPMSId(
            false, // isGuest - this is a member
            accountId,
            existingPmsIds,
            request,
            true
        );
        Test.stopTest();

        // Then
        List<GuestPMSId__c> inserted = [
            SELECT CombineId__c, UnifyId__c, ChildId__c, ParentId__c
            FROM GuestPMSId__c
            WHERE Account__c = :accountId
        ];
        String expectedKey = 'HOTEL123_MEMBER456';
        String expectedChildId = expectedKey; // No _GST suffix for members
        String expectedCombineId = expectedKey + expectedChildId;
        
        Assert.areEqual(expectedCombineId, inserted[0].CombineId__c, 
            'CombineId should be key + childId');
        Assert.areEqual(expectedCombineId, inserted[0].UnifyId__c, 
            'UnifyId should match CombineId');
        Assert.areEqual(expectedChildId, inserted[0].ChildId__c, 
            'ChildId should be key without _GST for members');
        Assert.areEqual(expectedKey, inserted[0].ParentId__c, 
            'ParentId should be the base key');
    }

    // ─── Helper Methods ──────────────────────────────────────────────────

    /**
     * Builds test AccountRequest with customer data
     */
    private static AccountListener.AccountRequest buildTestRequest(
        String hotelId, 
        String guestPMSId
    ) {
        AccountListener.AccountRequest request = new AccountListener.AccountRequest();
        // Use Account SObject for customer to match AccountListener.AccountRequest.customer type
        Account acc = new Account();
        acc.hotel_Id__pc = hotelId;
        acc.Guest_Id_PMS__c = guestPMSId;
        request.customer = acc;
        return request;
    }
}
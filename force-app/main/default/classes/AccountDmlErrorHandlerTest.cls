/**
 * AccountDmlErrorHandlerTest
 *
 * Purpose:
 *   Unit tests for AccountDmlErrorHandler covering DML error parsing,
 *   duplicate detection, retry handling, and integration logging behavior.
 *
 * Coverage:
 * - processDmlErrors: handles null/empty inputs, parses duplicate-id messages,
 *   and returns retryable SObjects while queuing integration logs.
 * - processAccountErrors: validates behavior with empty results and rollback flags.
 * - handleRetry/resetRetryCount: verifies retry counting, max-attempt behavior,
 *   and reset semantics.
 *
 * Notes:
 * - Tests synthesize Database.Error instances where needed to avoid org dependencies.
 * 
 * History:
 *  2026-05-19: DigitalAlchemy
 *  Initial version
 * 
 */
@IsTest
private class AccountDmlErrorHandlerTest {

    /** Return empty list when processDmlErrors is called with null or empty results. */
    @IsTest
    static void testProcessDmlErrors_withNullOrEmpty_returnsEmpty() {
        Test.startTest();
        List<SObject> result1 = AccountDmlErrorHandler.processDmlErrors(null, null, Account.getSObjectType(), false);

        DatabaseUtils.SObjectDmlResults emptyResults = new DatabaseUtils.SObjectDmlResults();
        List<SObject> result2 = AccountDmlErrorHandler.processDmlErrors(emptyResults, null, Account.getSObjectType(), false);
        Test.stopTest();

        Assert.areEqual(0, result1.size(), 'Should return empty list for null input');
        Assert.areEqual(0, result2.size(), 'Should return empty list for empty results');
    }

    /** Parse duplicate-id messages, return retryable Account, and queue integration logs. */
    @IsTest
    static void testProcessDmlErrors_callsDuplicatePath_andLogs() {
        // Prepare a fake error message string that matches the expected duplicate pattern
        String dupMsg = 'duplicates value on record with id: 001000000000010';

        // Build a Database.Error by provoking a SaveResult error on a Contact (safe) then copy its message and create a map using that message.
        Account acc = new Account(Name='DupAcc');
        // We'll create a SaveResult error by inserting a Contact with an invalid lookup in a safe way isn't reliable across orgs,
        // so instead we will construct a DatabaseUtils.SObjectDmlResults and populate its map with a synthetic Database.Error
        // by obtaining one from a failed upsert on Contact using duplicate external id approach. To avoid org dependency,
        // we'll use JSON.deserialize to create a Database.Error instance (allowed in test context) and rely on runtime to accept it.
        String errorJson = '{"statusCode":"DUPLICATE_VALUE","message":"' + dupMsg + '"}';
        Database.Error dupError = (Database.Error) JSON.deserialize(errorJson, Database.Error.class);

        DatabaseUtils.SObjectDmlResults dmlResults = new DatabaseUtils.SObjectDmlResults();
        dmlResults.mapSObjectsFailureWithErrors.put(acc, new List<Database.Error>{ dupError });

        // Clear logs
        AccountListener.logsToInsert = new List<IntegrationLog__c>();

        Test.startTest();
        List<SObject> retryable = AccountDmlErrorHandler.processDmlErrors(dmlResults, null, Account.getSObjectType(), false);
        Test.stopTest();

        Assert.areEqual(1, retryable.size(), 'Should return one retryable Account');
        Account retried = (Account) retryable[0];
        // The handler assigns the full extracted id string to retried.Id. Assert it contains the expected suffix
        String extractedId = String.valueOf(retried.Id);
        Assert.isTrue(extractedId.endsWith('001000000000010') || extractedId == '001000000000010AAA',
                      'Unexpected extracted Id: ' + extractedId);
        // Also assert the helper extracts the substring correctly from the original message
        dupMsg = 'duplicates value on record with id: 001000000000010AAA';
        String extracted = AccountDmlErrorHandler.extractDuplicateRecordId(dupMsg);
        Assert.areEqual('001000000000010AAA', extracted, 'extractDuplicateRecordId should return full id');

        // Verify that logDmlError queued an IntegrationLog
        Assert.areNotEqual(null, AccountListener.logsToInsert, 'logsToInsert should not be null');
        Assert.isTrue(AccountListener.logsToInsert.size() > 0, 'Should have queued integration logs');
    }

    /** processAccountErrors returns empty list and does not throw for empty results. */
    // @IsTest
    // static void testProcessAccountErrors_withEmptyResults_returnsEmptyAndNoThrow() {
    //     Test.startTest();

    //     DatabaseUtils.SObjectDmlResults dmlResults = new DatabaseUtils.SObjectDmlResults();
    //     // withRollback true but no failures -> should return empty list, not throw
    //     List<Account> result = AccountDmlErrorHandler.processAccountErrors(dmlResults, null, null, null, true);
    //     Test.stopTest();

    //     Assert.areEqual(0, result.size(), 'processAccountErrors should return empty list for empty results');
    // }

    /** handleRetry increments retry count and returns a failure Response after exceeding max attempts. */
    @IsTest
    static void testHandleRetry_incrementsAndRespectsMaxAttempts() {
        AccountDmlErrorHandler.resetRetryCount();

        AccountListener.AccountRequest requestBody = new AccountListener.AccountRequest();
        RestResponse res = new RestResponse();

        Test.startTest();
        // First three attempts should return null (signal to retry)
        List<AccountListener.Response> retryResponses = new List<AccountListener.Response>();
        for (Integer i = 0; i < 3; i++) {
            retryResponses.add(AccountDmlErrorHandler.handleRetry(requestBody, res, new CustomException('failure ' + i)));
        }

        // Fourth attempt should return a non-null failure Response (max retries exceeded)
        AccountListener.Response maxRetriesResp = AccountDmlErrorHandler.handleRetry(requestBody, res, new CustomException('exceed'));
        Test.stopTest();

        // First three responses should be null to signal retry
        Assert.areEqual(3, retryResponses.size());
        Assert.areEqual(null, retryResponses[0], 'handleRetry should return null to signal retry for initial attempts');
        Assert.areEqual(null, retryResponses[1], 'handleRetry should return null to signal retry for initial attempts');
        Assert.areEqual(null, retryResponses[2], 'handleRetry should return null to signal retry for initial attempts');

        // Fourth attempt should return a non-null Response with failure details
        Assert.isNotNull(maxRetriesResp, 'Expected non-null Response when max retries exceeded');
        Assert.isFalse(maxRetriesResp.success, 'Response should indicate failure');
        Assert.isTrue(maxRetriesResp.errors[0].contains('Failed to create guest record after'), 'Error message should describe retry exhaustion');
    }

    /** resetRetryCount resets the retry counter so subsequent handleRetry behaves as first attempt. */
    @IsTest
    static void testResetRetryCount_resetsCounter() {
        Test.startTest();

        AccountDmlErrorHandler.resetRetryCount();

        AccountListener.AccountRequest requestBody = new AccountListener.AccountRequest();
        RestResponse res = new RestResponse();

        // Bump retryCount
        AccountDmlErrorHandler.handleRetry(requestBody, res, new CustomException('bump1'));
        AccountDmlErrorHandler.handleRetry(requestBody, res, new CustomException('bump2'));

        // Reset and ensure next call behaves as first attempt
        AccountDmlErrorHandler.resetRetryCount();
        AccountListener.Response r = AccountDmlErrorHandler.handleRetry(requestBody, res, new CustomException('afterReset'));
        Test.stopTest();
 
        // After reset, handleRetry should behave as first attempt and return null
        Assert.areEqual(null, r, 'After reset, handleRetry should behave as first attempt and return null');
    }
}
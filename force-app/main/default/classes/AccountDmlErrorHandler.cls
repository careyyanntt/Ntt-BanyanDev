/**
 * Utility class for handling DML errors with retry logic and logging.
 * Processes DatabaseUtils.SObjectDmlResults and manages duplicate value errors.
 */
public with sharing class AccountDmlErrorHandler {

    // ─── Constants ───────────────────────────────────────────────────────
    private static final Integer MAX_RETRY_ATTEMPTS = 3;
    private static Integer retryCount = 0;

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Processes DML result errors and returns retryable records
     * @param dmlResults The DML results containing errors
     * @param sobjectType The SObject type being processed
     * @return List of SObjects that can be retried (duplicate errors only)
     * @throws CustomException if non-duplicate errors occur or retry threshold is exceeded
     */
    public static List<SObject> processDmlErrors(
        DatabaseUtils.SObjectDmlResults dmlResults, 
        AccountListener.AccountRequest requestBody,
        Schema.SObjectType sobjectType,
        Boolean withRollback
    ) {
        List<SObject> retryableSObjects = new List<SObject>();

        if (dmlResults == null || dmlResults.mapSObjectsFailureWithErrors.isEmpty()) {
            return retryableSObjects;
        }

        for (SObject sObj : dmlResults.mapSObjectsFailureWithErrors.keySet()) {
            for (Database.Error databaseError : dmlResults.mapSObjectsFailureWithErrors.get(sObj)) {
                String dmlErrorMsg = databaseError.getMessage();
                String stackTrace = databaseError.getStatusCode() + ': ' + dmlErrorMsg;

                if (databaseError.getStatusCode() == System.StatusCode.DUPLICATE_VALUE) {
                    // Handle duplicate specifically
                    sObj.Id = extractDuplicateRecordId(dmlErrorMsg);
                    String customErrorMsg = String.format(
                        '[ACCOUNT] {0} tried to upsert but failed due to duplicate error, record id: {1}. Timestamp: {2}',
                        new List<String>{
                            sobjectType.getDescribe().getName(),
                            String.valueOf(sObj.Id),
                            System.now().format()
                        }
                    );

                    logDmlError(customErrorMsg, requestBody, stackTrace);
                    retryableSObjects.add(sObj);
                    if(withRollback && !retryableSObjects.isEmpty()){
                        throw new CustomException(customErrorMsg);
                    }
                } else {
                    // For non-duplicate errors, log and throw
                    String customErrorMsg = String.format(
                        '[ACCOUNT] {0} failed to upsert due to error: {1}. Timestamp: {2}',
                        new List<String>{
                            sobjectType.getDescribe().getName(),
                            dmlErrorMsg,
                            System.now().format()
                        }
                    );

                    logDmlError(customErrorMsg, requestBody, stackTrace);
                    throw new CustomException(customErrorMsg);
                }
            }
        }

        return retryableSObjects;
    }

    /**
     * Processes account upsert errors with retry mechanism
     * @param dmlResults The DML results containing errors
     * @param req The REST request for logging
     * @param res The REST response for logging
     * @param requestBody The original request body
     * @param withRollback Whether to throw exception for new records
     * @return List of retryable accounts
     * @throws CustomException if retry threshold exceeded or critical error occurs
     */
    // public static List<Account> processAccountErrors(
    //     DatabaseUtils.SObjectDmlResults dmlResults,
    //     RestRequest req,
    //     RestResponse res,
    //     AccountListener.AccountRequest requestBody,
    //     Boolean withRollback
    // ) {
    //     List<SObject> retryableSObjects = processDmlErrors(dmlResults, requestBody, Account.getSObjectType(), withRollback);
        
    //     List<Account> retryableAccounts = new List<Account>();
    //     for (SObject sObj : retryableSObjects) {
    //         retryableAccounts.add((Account)sObj);
    //     }

    //     // New record with duplicate - requires rollback
    //     if (withRollback && !retryableAccounts.isEmpty()) {
    //         throw new CustomException('[ACCOUNT] New account creation encountered duplicate error');
    //     }

    //     return retryableAccounts;
    // }

    /**
     * Handles retry logic with exponential backoff
     * @param req The REST request
     * @param res The REST response
     * @param ex The exception that triggered retry
     * @return Response object or null if retrying
     * @throws CustomException if max retries exceeded
     */
    public static AccountListener.Response handleRetry(
        AccountListener.AccountRequest requestBody, 
        RestResponse res, 
        CustomException ex
    ) {
        if (retryCount < MAX_RETRY_ATTEMPTS) {
            retryCount++;
            String dmlErrorMsg = ex.getMessage();
            String customErrorMsg = String.format(
                '[ACCOUNT] Guest Profile creation failed. Attempt: {0} out of {1}. Timestamp: {2}',
                new List<String>{
                    String.valueOf(retryCount),
                    String.valueOf(MAX_RETRY_ATTEMPTS),
                    System.now().format()
                }
            );
            String stackTrace = 'RETRY_ATTEMPT: ' + dmlErrorMsg;

            logRetryAttempt('DML-ERROR-RETRY', requestBody, customErrorMsg, stackTrace);
            return null; // Signal to retry
        } else {
            // Max retries exceeded — return a non-null response to signal the caller to stop
            String msg = '[ACCOUNT] Failed to create guest record after ' + retryCount +
                ' attempts, rolling back Guest Profile creation. Timestamp: ' +
                System.now().format();
            logRetryAttempt('DML-ERROR-MAX-RETRY', requestBody, msg, 'MAX_RETRIES_EXCEEDED');
            AccountListener.Response failResp = new AccountListener.Response();
            failResp.success = false;
            failResp.errors = new List<String>{msg};
            return failResp;
        }
    }

    /**
     * Resets the retry counter (call at start of new request)
     */
    public static void resetRetryCount() {
        retryCount = 0;
    }

    // ─── Private Helpers ─────────────────────────────────────────────────

    /**
     * Extracts the duplicate record ID from error message
     * @param errorMessage The DML error message
     * @return The extracted record ID
     */
    @TestVisible
    private static String extractDuplicateRecordId(String errorMessage) {
        if (String.isBlank(errorMessage)) {
            return null;
        }
        return errorMessage.substringAfter('duplicates value on record with id: ');
    }

    /**
     * Logs a DML error to integration logs
     * @param errorMessage The custom error message
     * @param stackTrace The stack trace
     * @param statusCode The HTTP status code
     */
    @TestVisible
    private static void logDmlError(String errorMessage, AccountListener.AccountRequest requestBody, String stackTrace) {
        logRetryAttempt('DML-ERROR', requestBody, errorMessage, stackTrace);
    }

    /**
     * Logs a retry attempt to integration logs
     * @param req The REST request
     * @param errorMessage The custom error message
     * @param stackTrace The stack trace
     */
    private static void logRetryAttempt(String functionName, AccountListener.AccountRequest requestBody, String errorMessage, String stackTrace) {
        AccountListener.ProcessLogResponse errorResponse = new AccountListener.ProcessLogResponse();
        errorResponse.id = '';
        errorResponse.success = false;
        errorResponse.errors = new List<String>{errorMessage};
        errorResponse.stackTrace = stackTrace;

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
            .functionName(functionName)
            .direction('Inbound')
            .statusCode('503')
            .requestBody(JSON.serialize(requestBody))
            .responseBody(JSON.serialize(errorResponse))
            .errorMessage(errorMessage)
            .errorStackTrace(stackTrace)
            .build();

        AccountListener.logsToInsert.add(log);

        if (!AccountListener.logsToInsert.isEmpty() && functionName == 'DML-ERROR-RETRY') {
            DatabaseUtils.insertSObjects(AccountListener.logsToInsert, false);
            AccountListener.logsToInsert.clear();
        }
    }
}
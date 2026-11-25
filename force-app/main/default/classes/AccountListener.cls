/**
 * REST API endpoint for guest profile creation and updates.
 * This class serves as a thin orchestration layer that delegates business logic to specialized service classes.
 * 
 * Architecture:
 * - GuestManagementService: Unified service layer for all guest profile operations
 * - AccountGuestProfileService: Guest matching and profile construction
 * - AccountBlacklistValidator: Email/phone validation rules
 * - AccountContactPointService: Contact point processing
 * - AccountGuestPMSIdService: PMS ID management
 * - AccountDmlErrorHandler: Error handling and retry logic
 * 
 * @group Integration
 * @see GuestManagementService
 * @see AccountGuestProfileService
 * @see AccountBlacklistValidator
 * @see AccountContactPointService
 * @see AccountGuestPMSIdService
 * @see AccountDmlErrorHandler
 */
@RestResource(urlMapping='/v1/account/*')
global with sharing class AccountListener {

    // ─── Class Variables ─────────────────────────────────────────────────

    /** Integration logs accumulated during request processing */
    global static List<IntegrationLog__c> logsToInsert = new List<IntegrationLog__c>();

    // ─── REST Endpoints ──────────────────────────────────────────────────

    /**
     * POST endpoint to create or update guest profiles.
     * Processes incoming guest data including account information, contact points, and PMS IDs.
     * 
     * @return Response object containing success status and created record ID or error details
     * @httpPost
     * @example
     * POST /services/apexrest/v1/account/
     * {
     *   "customer": { "FirstName": "John", "LastName": "Doe", ... },
     *   "emails": [...],
     *   "phones": [...],
     *   "addresses": [...]
     * }
     */
    @httpPost 
    global static Response insertAccount(){
        TriggerActivation.getInstance().isRunTrigger = false;
        RestRequest req = RestContext.request;
        RestResponse res = Restcontext.response;
        AccountDmlErrorHandler.resetRetryCount();
        return processGuestProfile(req, res);
    }

    // ─── Private Methods ─────────────────────────────────────────────────

    /**
     * Processes guest profile creation/update request with comprehensive error handling.
     * 
     * Processing Flow:
     * 1. Deserialize request body
     * 2. Delegate to GuestManagementService for complete profile processing
     *    - Guest matching (PMS ID → Email → Phone)
     *    - Blacklist validation
     *    - Account upsert
     *    - GuestPMSId processing
     *    - Contact point (email/phone) processing
     * 3. Log response
     * 
     * Error Handling:
     * - DMLException: Handles integrity, missing field, and duplicate errors with appropriate status codes
     * - CustomException: Implements retry logic via AccountDmlErrorHandler
     * - GuestManagementServiceException: Wraps service-layer errors
     * - Generic Exception: Rolls back and returns 500 error
     * 
     * @param req The REST request containing guest profile data
     * @param res The REST response to populate
     * @return Response object with success status and record ID or error details
     */
    private static Response processGuestProfile(RestRequest req, RestResponse res){
        Response resp;
        Savepoint sp = Database.setSavepoint();

        // Step 1: Deserialize request body
        String reqBodytxt = req.requestBody.toString();    
        AccountRequest requestBody = (AccountRequest)JSON.deserialize(reqBodytxt, AccountRequest.class); 
        try{
            // Step 2: Process complete guest profile using GuestManagementService
            // This unified service handles:
            // - Guest matching (PMS ID → Email → Phone)
            // - Blacklist validation
            // - Account upsert with error handling
            // - GuestPMSId processing
            // - Contact point (email/phone) processing
            GuestManagementService.GuestProfileResult profileResult = 
                GuestManagementService.processCompleteGuestProfile(requestBody);

            // Step 3: Build success response
            resp = handleSuccess(res, requestBody.customer.Id);

        }catch(GuestManagementService.GuestManagementServiceException ex){
            // Handle GuestManagementService-specific exceptions
            Database.rollback(sp);
            resp = handleError(res, ex, 500); // Internal Server Error
        }catch(CustomException ex){
            // Handle custom exceptions with retry logic
            Database.rollback(sp);
            Response retryResp = AccountDmlErrorHandler.handleRetry(requestBody, res, ex);
            if(retryResp == null){
                // Retry requested - recursively call processGuestProfile
                return processGuestProfile(req, res);
            }else{
                // Max retries exceeded — retryResp already carries the failure message
                res.statusCode = 503;
                res.addHeader('Content-Type', 'application/json');
                resp = retryResp;
            }
        }catch(Exception ex){
            // Handle all other exceptions
            Database.rollback(sp);
            resp = handleError(res, ex); // 500 Internal Server Error
        }

        // Step 9: Log the response to IntegrationLog__c
        if(resp != null){
            IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder()
                .functionName('POST-Account')
                .direction('Inbound')
                .statusCode(String.valueOf(res.statusCode))
                .requestBody(RestContext.Request.requestBody.toString())
                .responseBody(JSON.serialize(resp))
                .errorMessage(String.join(resp.errors, ',\n'))
                .errorStackTrace(resp.stackTrace)
                .build();
            logsToInsert.add(log);
        }

        // Step 10: Persist integration logs
        if(!logsToInsert.isEmpty()){            
            DatabaseUtils.insertSObjects(logsToInsert, false);
            logsToInsert.clear();
        }

        return resp;
    }

    // ─── Response Handlers ───────────────────────────────────────────────

    /**
     * Builds a successful HTTP 200 response with the created/updated customer ID.
     * 
     * @param res The REST response to populate
     * @param customerId The ID of the created or updated Account record
     * @return Response object with success=true and the customer ID
     */
    @TestVisible
    private static Response handleSuccess(RestResponse res, Id customerId){
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = customerId;
        resp.success = true; 
        resp.errors = new List<String>();
        return resp;
    }

    /**
     * Builds an HTTP 500 error response from an exception.
     * 
     * @param res The REST response to populate
     * @param ex The exception that occurred
     * @return Response object with success=false and error details
     */
    @TestVisible
    private static Response handleError(RestResponse res, Exception ex){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');
        
        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();
        return resp;
    }

    /**
     * Builds an error response with a custom HTTP status code.
     * 
     * @param res The REST response to populate
     * @param ex The exception that occurred
     * @param statusCode The HTTP status code to return
     * @return Response object with success=false and error details
     */
    @TestVisible
    private static Response handleError(RestResponse res, Exception ex, Integer statusCode){
        res.statusCode = statusCode;
        res.addHeader('Content-Type', 'application/json');
        
        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();
        return resp;
    }

    /**
     * Builds an HTTP 500 error response from a string message.
     * 
     * @param res The REST response to populate
     * @param message The error message
     * @return Response object with success=false and error message
     */
    @TestVisible
    private static Response handleError(RestResponse res, String message){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{message};
        return resp;
    }

    // ─── Inner Classes ───────────────────────────────────────────────────

    /**
     * Response wrapper for internal error logging.
     * Used by AccountDmlErrorHandler for logging DML errors.
     */
    global class ProcessLogResponse{
        /** The Salesforce record ID if available */
        public String id;
        /** Whether the operation was successful */
        public Boolean success;
        /** List of error messages */
        public List<String> errors;
        /** Full stack trace of the error */
        public String stackTrace;
    }

    /**
     * Request wrapper for incoming guest profile data.
     * Deserializes the POST request body.
     */
    global class AccountRequest{
        /** Request type identifier */
        global String type;
        /** Account/Customer record with standard and custom fields */
        global Account customer;
        /** List of ContactPointEmail records to process */
        global List<ContactPointEmail> emails;
        /** List of ContactPointPhone records to process */
        global List<ContactPointPhone> phones;
        /** List of address information */
        global List<AddressInfo> addresses;
    }

    /**
     * Address information wrapper.
     * Contains guest address details from the request.
     */
    global class AddressInfo{
        /** City name */
        global String cityName; 
        /** State/province code */
        global String state; 
        /** Address line 1 */
        global String address1; 
        /** Address line 2 */
        global String address2; 
        /** ISO country code */
        global String countryCode; 
        /** Full country name */
        global String countryValue;
        /** Address type code */
        global String type; 
        /** Address type description */
        global String typeDescription;
        /** Whether this is the primary address */
        global Boolean isPrimary;
    }

    /**
     * REST API response wrapper.
     * Returned to the calling system with operation results.
     */
    global class Response{
        /** The created or updated Account record ID */
        global Id id;
        /** Whether the operation was successful */
        global Boolean success;
        /** List of error messages if unsuccessful */
        global List<String> errors;
        /** Stack trace if an error occurred (not exposed to caller) */
        private String stackTrace;
    }
}
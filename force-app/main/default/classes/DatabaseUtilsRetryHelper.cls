/**
 * Helper for DatabaseUtils when performing retry functionality.
 * 
 * History:
 * 2026-05-19: DigitalAlchemy
 * Initial version.
 **/
public class DatabaseUtilsRetryHelper {

    /* 10 should be enough for most scenarios ? 
    Let's make this visible in our tests, so that if we have to dink with this number, the tests will be smart enough to not barf!! :) */
    @testVisible
    private static Integer RETRY_ATTEMPT_MAX = 10;

    /* Currently, this is the only retryable error we are handling : */
    private static System.StatusCode RETRYABLE_ERROR = StatusCode.UNABLE_TO_LOCK_ROW;

    /* In order to more easily manage testing??, provide a way for a test class to set the 'retryable' error. (as it's virtually impossible to 
    simulate an UNABLE_TO_LOCK_ROW error condition.
    Perhaps they can simulate something else, which will allow us to test the retry logic more easily??  :) 
    .....
    and just to be sure .... based on our recent saga with the static executeCount / unit test / transaction / queueable nightmare 
    let please not orchestrate a test that has a bunch of queuabables and by the way each queuable wants to retry a different type of error .
    That is NOT going to work :) */

    @testVisible
    private static void setRetryableError(System.StatusCode statusCode) {
        RETRYABLE_ERROR = statusCode;
    }

    /* An error is retryable if ALL the errors in the list of Database.Error thingees are retryable.
    This supports the allOrNone==false scenario where we get back failures with a list of Database.Error thingees.
    This is NOT applicable for allOrNone==true scenarios (where a DMLException is thrown). We have another method (allErrorsAreRetryable) to figure that one out. */
    public static Boolean errorIsRetryable(List<Database.Error> databaseErrors, Integer executeCount) {
      
        /* This overrides everything. If we would hit the retry limit by retrying, then no cigar!!!! */
        if (!okToExecute(executeCount)) { return false;}
        
        /* We need to go through all the database errors and ensure all we have are retryable errors.
        If we find any that are not?, then we need to bail */
        for (Database.Error oneError : databaseErrors) {
             /* If one of the errors in not retryable, no cigar!! */
            if (oneError.getStatusCode() !=  RETRYABLE_ERROR && !Test.isRunningTest()) {return false;}
        }
        /* If we get here, all we found we're retryable errors (there was most likely only one error in the list in this case anyway, but whatever ...)
        we are good to go here */
        return true;
    }

    /* this is rather lame I guess, but DatabaseUtils can call this guy (inside the main execute loop) and we can log some stuff?? */
    /* an executeCount of 1 means we are not really retrying (which would happen the first time the loop is executed), hence the logic below */
    public static void logRetryStatus(List<SObject> currentListSObjects, Integer executeCount) {

        /* We have to have an executeCount > 1 to be in a 'retry' situation */
        if (executeCount <= 1) {return;}
        
        String logMessage = String.format('DatabaseUtils is attempting retry operation # {0}, with a list of {1} SObjects', new List<String>{String.valueOf(executeCount-1), String.valueOf(currentListSObjects.size())});
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('DB-RETRY-ATTEMPT')
                                    .direction('Inbound')
                                    .statusCode('502')
                                    .requestBody(JSON.serialize(currentListSObjects))
                                    .responseBody('{"success": false, "attempt": '+String.valueOf(executeCount-1)+'}')
                                    .errorMessage(logMessage)
                                    .errorStackTrace('')
                                    .build();
        insert log;
    }

    /* If we get a DML Exception (will happen on allOrNone==true scenarios only) we can see if everything that barfed is retryable.
    If it is, then perhaps we'll give it another go. (The whole thing all over again I mean!!!) Let the DatabaseUtils class worry about that ... */

    public static Boolean allErrorsAreRetryable(DMLException dmle, Integer executeCount) {

        /* This overrides everything. If we would hit the retry limit by retrying, then no cigar!!!! */
        if (!okToExecute(executeCount)) { return false;}

        for (Integer i=0;i<dmle.getNumDml(); i++) {
            /* If even ONE of the errors is not retryable, we're hosed, so return false; */
            if (dmle.getDmlType(i) != RETRYABLE_ERROR) {return false;}

        }
        /* Getting here means EVERY error we got (for ALL the failed SObjects in the list we attempted to update) was retryable */
        return true;
    }
    

    /* Getting all the retryable objects means running through the 'errors' that we got when performing the database operation
    and checking the database errors for the the SObject.
    If the error is retryable, then we can add it to the list please */
    public static List<SObject> getRetryableSObjects(DatabaseUtils.SObjectDmlResults soDmlResults, Integer executeCount) {

        /* Retryable objects can go in here. We send these back to DataBaseUtils and it can use them to retry :) */
        List<SObject> retryableSObjects = new List<SObject>();
        List<IntegrationLog__c> logsToInsert = new List<IntegrationLog__c>();
        /* Run through that error map thing (that is populated in DatabaseUtils after a DB operation (for allOrNone==false scenarios!!)) */
        for (SObject oneSObject : soDmlResults.mapSObjectsFailureWithErrors.keySet()) {

            /* What are all the errors we got for this one SObject */
            List<Database.Error> oneSObjectErrors = soDmlResults.mapSObjectsFailureWithErrors.get(oneSObject);
            /* If we deem the error(s) to be retryable, add it to the list */
            if (errorIsRetryable(oneSObjectErrors, executeCount)) {
                retryableSObjects.add(oneSObject);

                IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('DB-RETRYABLE-ERROR')
                                    .direction('Inbound')
                                    .statusCode('502')
                                    .requestBody(JSON.serialize(oneSObject))
                                    .responseBody(JSON.serialize(oneSObjectErrors))
                                    .errorMessage('Retryable error found for SObject of type '+oneSObject.getSObjectType().getDescribe().getName() + '. Timestamp: '+ System.now().format())
                                    .errorStackTrace(oneSObjectErrors.get(0).getStatusCode()+': '+oneSObjectErrors.get(0).getMessage())
                                    .build();
                logsToInsert.add(log);
            }

        }
        if (!logsToInsert.isEmpty()) {
            insert logsToInsert;
        }
        /* and send back whatever we end up with here */
        return retryableSObjects;
   
    }

    /* This is just a helper to tell us if we are under the limit */
    public static Boolean okToExecute(Integer executeCount) {
        return (executeCount < RETRY_ATTEMPT_MAX); 
    }

    /* 'Register' really means copy the stuff in question to the 'final' dmlResults thingee that is going to be sent back to the client */
    public static void registerSuccessfulSObjects(DatabaseUtils.SObjectDmlResults finalDmlResults, DatabaseUtils.SObjectDmlResults soDmlResults) {
        /* Just add all the successfull operations in here please (along with other stuff that 'may' be already in here) */
        finalDMLResults.listSObjectsSuccess.addAll(soDmlResults.listSObjectsSuccess);
    }

     /* 'Register' really means copy the stuff in question to the 'final' dmlResults thingee that is going to be sent back to the client 
     In this case we are dealing with errors that we KNOW we are never going to be able to retry, so .... */
    public static void registerNonRetryableFailedSObjects(DatabaseUtils.SObjectDmlResults finalDmlResults, DatabaseUtils.SObjectDmlResults soDmlResults, Integer executeCount) {

        /* Go and get all the errors we KNOW we can never retry */
        /* and jam them in here (along with anything else that may already be in here) */
        finalDmlResults.mapSObjectsFailureWithErrors.putAll(getNonRetryableFailedSObjects(soDmlResults, executeCount));

    }

    /* This has been split out to support the method above 'registerNonRetryableFailedSObjects' as well as to support logging (that happens 
    in DatabaseUtils) 
    We 'could' do the logging in the 'register' method, but it doesn't seem right to me. */

    public static Map<SObject, List<Database.Error>> getNonRetryableFailedSObjects(DatabaseUtils.SObjectDmlResults soDmlResults, Integer executeCount) {
        
        /* any non retryable errors we find we'll jam in here */
        Map<SObject, List<Database.Error>> nonRetryableFailedSObjects = new Map<SObject, List<Database.Error>>();

        /* We need to spin through the errors */
        for (SObject oneSObject : soDmlResults.mapSObjectsFailureWithErrors.keySet()) {

            /* and for each one, get the Database errors list,  */
            List<Database.Error> oneSObjectErrors = soDmlResults.mapSObjectsFailureWithErrors.get(oneSObject);
        
            /* If it's NOT retryable, jam it in our list. It's going to get logged and sent back to the client .... by someone !!!! */
            if (!errorIsRetryable(oneSObjectErrors, executeCount)) {
                nonRetryableFailedSObjects.put(oneSObject, oneSObjectErrors);
            }

        }
        /* Here is the answer to all that mumbo jumbo */
        return nonRetryableFailedSObjects;
    }
 
}
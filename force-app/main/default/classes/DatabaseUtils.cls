/**
 * Centralize ALL DML operations in here.
 * 
 * History:
 * 2026-05-19: DigitalAlchemy
 * Initial Version.
 * 
 **/
public class DatabaseUtils {

    public static final String DML_ACTION_UPDATE = 'update';
    public static final String DML_ACTION_INSERT = 'insert';
    public static final String DML_ACTION_DELETE = 'delete';
    public static final String DML_ACTION_UPSERT = 'upsert';
    
    /**
     * @description Inner class to hold the results of DML operations.
     **/
    public class SObjectDmlResults {

        public List<SObject> listSObjectsSuccess {get; private set;}
        public Map<SObject, List<Database.Error>> mapSObjectsFailureWithErrors {get; private set;}

        /* Standard constructor */
        public SObjectDmlResults() {
            listSObjectsSuccess = new List<SObject>();
            mapSObjectsFailureWithErrors = new Map<SObject, List<Database.Error>>();
        }
    }   
    
    /**
     * @description Utility method to update a list of SObjects. See maintainSObjects() comments for details.
     **/
    public static SObjectDmlResults updateSObjects(List<SObject> listSObjects, Boolean allOrNone) {
       return maintainSObjectsWithRetry(listSObjects, allOrNone, DML_ACTION_UPDATE);   
    }
    
    /**
     * @description Utility method to insert a list of SObjects. See maintainSObjects() comments for details.
     **/
    public static SObjectDmlResults insertSObjects(List<SObject> listSObjects, Boolean allOrNone) {
       return maintainSObjectsWithRetry(listSObjects, allOrNone, DML_ACTION_INSERT);   
    }
    
    /**
     * Utility method to delete a list of SObjects. See maintainSObjects() comments for details.
     **/
    public static SObjectDmlResults deleteSObjects(List<SObject> listSObjects, Boolean allOrNone) {
       return maintainSObjectsWithRetry(listSObjects, allOrNone, DML_ACTION_DELETE);   
    }

    /**
     * Utility method to upsert a list of SObjects. See maintainSObjects() comments for details.
     **/
    public static SObjectDmlResults upsertSObjects(List<SObject> listSObjects, Boolean allOrNone, Schema.SObjectField upsertIdField) {
        return maintainSObjectsWithRetry(listSObjects, allOrNone, DML_ACTION_UPSERT, upsertIdField);   
     }

     /* For the non 'upsert' cases, we'll want to provide a proxy into the main worker method, passing in an empty upsertIdField */
     private static SObjectDmlResults maintainSObjectsWithRetry(List<SObject> listSObjects, Boolean allOrNone, String dmlAction) {
        /* We do not know about an external Id for an upsert operation so we do this : */
        return maintainSObjectsWithRetry(listSObjects,allOrNone,dmlAction,null);
    }

   /**
    * This is the new 'common' method for ALL DML operations. It's job is to manage 'retry' logic.
    * This method basically sits in between the public methods (defined above) and the worker 'maintainSObjects' thingee.
    * In here we'll attempt to retry failed database options where appropriate.....    
    **/
     private static SObjectDmlResults maintainSObjectsWithRetry(List<SObject> listSObjects, Boolean allOrNone, String dmlAction, Schema.SObjectField upsertIdField) {

        /* How many times have we executed so far? */ 
        Integer executeCount = 0;
         
        /* Because we are doing 'retry' stuff in here, the dml results we get back from maintainSObjects are not necessarily the ones we'll 
        be sending back to the client. Here we store actual results we are going to send back !! */
        SObjectDmlResults finalDMLResults = new SObjectDmlResults();

        /* Any time we do a 'maintainSObjects' (first time, or part of a retry or whatever), the results of that particular operation end up in here */
        SObjectDmlResults soDmlResults = new SObjectDmlResults();

        /* Retry logic 'may' potentially change the list of SObjects we are attempting to insert / update. We'll use this list to store
        the 'active'  sObjects we are working with. Of course, to start off with here, it is the original list we were given */
        List<SObject> currentListSObjects = new List<SObject>(listSObjects);

        /* We can keep going while we are allowed to execute (most likely as we are under the retry limit) 
        AND we actually have something to do !!! */
       while (DatabaseUtilsRetryHelper.okToExecute(executeCount) && !currentListSObjects.isEmpty()) 
       {

            /* bump execution count */
            executeCount++;

            /* Not sure if this is going to be any use to us, but will log any retry attempts */
            DatabaseUtilsRetryHelper.logRetryStatus(currentListSObjects, executeCount);

            try {
                
                /* Perform the database operation on the currently active list of SObjects. The first time through
                here, these will be the same as what we were originally given */
                soDmlResults = maintainSObjects(currentListSObjects, allOrNone, dmlAction, upsertIdField);

                /* Anything 'good' that happens we should store in the 'final' result (that will go back to the client) */
                DatabaseUtilsRetryHelper.registerSuccessfulSObjects(finalDMLResults, soDmlResults);
                /* Anything 'bad' that happens that we are not going to be able to retry, we should store here too !! (this will be going back to the client */
                DatabaseUtilsRetryHelper.registerNonRetryableFailedSObjects(finalDMLResults, soDmlResults, executeCount);
                /* Check for errors here, and if we find any (that we CANNOT retry), we need to publish them :)
                Remember that we don't even get here if this is an allOrNone == true scenario
                In that scenario, the code barfs with a DMLException, so go take a look at the catch for that guy to see how it works */

                /* We'll want to clear this out here to be safe.  */
                currentListSObjects = new List<SObject>();

                /* If we got any errors */
                if (!soDmlResults.mapSObjectsFailureWithErrors.isEmpty()) {

                    /* Let's figure out what (out of that list) that we can retry */
                    currentListSObjects = DatabaseUtilsRetryHelper.getRetryableSObjects(soDmlResults, executeCount);
                    /* and we'll log stuff we know that we CANT retry */
                }       
                
            }

            /* Hard Errors (that we can never retry are caught here
            These aren't really DML Exception's . These are user error type things. THe list of objects is null and stuff like that) 
            or any other bad stuff that happens up there!!! */
            catch (CustomException atie) {
                /* and just totally barf!! */
                throw atie;

            }
            
            /* DMLException is going to be thrown when we are doing an allOrNone==true and we get errors */
            catch (DMLException dmle) {
    
                /* Note here that we pass the original listOfSObjects in along with the DMLException, as we want
                to log the actual row details as well (and there could be more than one, so just let the manager figure it all out) */
                
                /* See here we are logging (and barfing) if we CANNOT retry this error (because we found at least one error that
                we CANNOT retry)
                If it's deemed that ALL errors we encountered are retryable , we'll end up just going around the loop again */
                if (!DatabaseUtilsRetryHelper.allErrorsAreRetryable(dmle, executeCount)) {
                    throw dmle;
                }
            }
      }

        /* Whatever ends up in here is the best we can do after retry logic has been performed */
        return finalDMLResults;
     }

    /**
    * @description Maintain (insert, update, delete) a given list of SObjects.
    * 
    * @param listSObjects
    * List of SObjects to update. It is assumed this list is all of the same object type.
    * 
    * @param allOrNone:
    * If  set to TRUE, the entire list of objects will be committed  or rolled back. 
    * If set to FALSE, successfully processed records are committed, while records with errors are 
    * not. An SObjectDmlResults object (inner class for this class) is returned. 
    * 
    * @param upsertIdField
    * This field is used in conjunction with the upsert operation, (and ONLY the upsert operation) and controls which field to use
    * when determining a match (and whether we are really going to do an insert or an update) 
    * 
    * @return DatabaseHelper.SObjectDmlResults
    * Populated with the results of the insert, update, or delete.
    **/
    private static SObjectDmlResults maintainSObjects(List<SObject> listSObjects, Boolean allOrNone, String dmlAction, Schema.SObjectField upsertIdField) {

        /* Do some basic checks up front, and just barf if basic stuff is not taken care of */
        if (listSObjects == null) {
            throw new CustomException('The list of SObjects to update cannot be null.');
        } else if (listSObjects.size() + Limits.getDMLRows() > Limits.getLimitDMLRows()) {
            String exceptionMsg = 'Need to stop processing to avoid hitting a DML row governor limit.  There are too many records to process.' + '<br/>';
			exceptionMsg += '<br/>' + ' Object List Size: ' + listSObjects.size();
			exceptionMsg += '<br/>' + ' Number of DML Rows already processed: ' + Limits.getDMLRows();
			exceptionMsg += '<br/>' + ' DML Row Limit: ' + Limits.getLimitDMLRows();
            throw new CustomException(exceptionMsg);
        } 
        
        /* Dude?? */
        if (dmlAction == null) {
            throw new CustomException('The DML action (update, insert, upsert, etc.) cannot be null.');
        }
        
        /* Our wrapper object in which we return all the results (good or bad) */
        SObjectDmlResults soDmlResults = new SObjectDmlResults();
        
        Database.SaveResult[] listSaveResults;
        Database.UpsertResult[] listUpsertResults;
        Database.DeleteResult[] listDeleteResults;
        

        if (dmlAction == DML_ACTION_UPDATE) {
        listSaveResults = Database.update(listSObjects, allOrNone); 
        } else if (dmlAction == DML_ACTION_INSERT) {
            listSaveResults = Database.insert(listSObjects, allOrNone);
        } else if (dmlAction == DML_ACTION_UPSERT) {
            listUpsertResults = upsertIdField != null 
            ? Database.upsert(listSObjects, upsertIdField, allOrNone)
            : Database.upsert(listSObjects, allOrNone);
        } else if (dmlAction == DML_ACTION_DELETE) {
            listDeleteResults = Database.delete(listSObjects, allOrNone);
        }
      
        /* Inserts and Updates use this list */
        if (listSaveResults != null) {
            for (Integer i = 0; i < listSaveResults.size(); i++){  
                Database.SaveResult saveResult = listSaveResults.get(i);
                SObject so = listSObjects.get(i);
                if(!saveResult.isSuccess()) {
                    soDmlResults.mapSObjectsFailureWithErrors.put(so, saveResult.getErrors());
                } else {
                    soDmlResults.listSObjectsSuccess.add(so);
                } 
            }
        } 
        /* Upserts use this list */
        else if (listUpsertResults != null) {
            for (Integer i = 0; i < listUpsertResults.size(); i++){  
                Database.UpsertResult upsertResult = listUpsertResults.get(i);
                SObject so = listSObjects.get(i);
                if(!upsertResult.isSuccess()) {
                    soDmlResults.mapSObjectsFailureWithErrors.put(so, upsertResult.getErrors());
                } else {
                    soDmlResults.listSObjectsSuccess.add(so);
                } 
            }
        }
        /* and Deletes use this list */
        else if (listDeleteResults != null) {
            for (Integer i = 0; i < listDeleteResults.size(); i++){ 
                Database.DeleteResult deleteResult = listDeleteResults.get(i);
                SObject so = listSObjects.get(i);
                if(!deleteResult.isSuccess()) {
                    soDmlResults.mapSObjectsFailureWithErrors.put(so, deleteResult.getErrors());
                } else {
                    soDmlResults.listSObjectsSuccess.add(so);
                }
            }
        }

        /* Regardless of what we were doing, everything goes in here */
        return soDmlResults;


    }
}
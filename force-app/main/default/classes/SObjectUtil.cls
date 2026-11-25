public without sharing class SObjectUtil {
    public static Map<String, String> sObjectTypeMapByPrefixID = new Map<String, String>();
    static {
		Map<String,Schema.SobjectType> describe = Schema.getGlobalDescribe();
		for(String s:describe.keyset()){
            sObjectTypeMapByPrefixID.put(describe.get(s).getDescribe().getKeyPrefix(),s);
        }
	}
    public static String getSObjectTypeByID(ID recordID) {
		return sObjectTypeMapByPrefixID.get(String.valueOf(recordID).substring(0,3));
	}
    public static String getMockUpSObjectId(String sObjectAPI, String suffix){
        String keyPrefix = Schema.getGlobalDescribe().get(sObjectAPI).getDescribe().getKeyPrefix();
        String suffix_15digits = suffix.leftPad(15, '0');
        return keyPrefix+suffix_15digits;
    }

    public static List<PicklistOption> picklistValues(String objectName, String fieldName) {
        List<PicklistOption> options = new List<PicklistOption>();
        List<Schema.DescribeSobjectResult> results = Schema.describeSObjects(new List<String>{objectName});
        for(Schema.DescribeSobjectResult res : results) {
            for (Schema.PicklistEntry entry : res.fields.getMap().get(fieldName).getDescribe().getPicklistValues()) {
                if (entry.isActive()) {
                    options.add(new PicklistOption(entry.getValue(), entry.getLabel()));
                }
            }
        }
        return options;
    }

    /**
     * Returns a single SObject for a given object Id with all fields populated.
     */
    public static SObject getObject(Id objectId) {
        Map<Id, SObject> mapSObjects = SObjectUtil.getObjects(new List<Id> {objectId});
        return mapSObjects.get(objectId);
    }

    /**
     * Returns a Map of SObjects with all fields populated for the List of objectIds. This
     * methods assumes the object Ids passed in are all for the same type of object.
     */
    public static Map<Id, SObject> getObjects(List<Id> objectIds) {

        // Put the results in the Map that is returned.
        Map<Id, SObject> mapSObjects = new Map<Id, SObject>();

        // Making sure there are ids to query for.
        if (objectIds == null || objectIds.isEmpty()) {
            System.debug('The list of Object Ids cannot be null or empty');
            return mapSObjects;
        }

        // Getting the Id of just the first Id in the list. All of the object Ids
        // must be of the same type, and we just need one to determine the type of
        // object (Schema.DescribeSObjectResult) we are working with.
        Id id = objectIds.get(0);
        Schema.DescribeSObjectResult describeSObject = id.getSObjectType().getDescribe();
        String objectName = describeSObject.name;

        // Build a list of all of the field names (API names) for the object.
        List<String> fieldNames = new List<String>();
        Map<String, Schema.SObjectField> fieldMap = describeSObject.fields.getMap();
        for(Schema.SObjectField sObjectField:fieldMap.values()) {
            fieldNames.add(sObjectField.getDescribe().getName());
        }

        // Perform the query of the data
        String query = 'SELECT ' + String.join(fieldNames, ', ');
        query += ' FROM ' + objectName;
        query += ' WHERE Id =: objectIds';
        List<sObject> sObjectList = Database.query(query);

        for (SObject sObj : sObjectList){
            mapSObjects.put((Id) sObj.get('Id'), sObj);
        }

        return mapSObjects;
    }

    /**
     * Returns a single SObject for a given record name with all fields populated.
     */
    public static SObject getObjectByName(String objectName, String recordName) {
        Map<String, SObject> mapSObjects = SObjectUtil.getObjectsByName(objectName, new List<String> {recordName});
        return mapSObjects.get(recordName);
    }

     /**
     * Returns a Map of SObjects with all fields populated for a list of given object record names. Only
     * one record will be returned for a given name even though records may exists with the same value
     * in the 'Name' field.
     */
    public static Map<String, SObject> getObjectsByName(String objectName, List<String> listRecordNames) {
        Map<String, SObject> sObjectsMap = new Map<String, SObject>();

        if (objectName == null) {
            System.debug('Object Name cannot be null!');
            return sObjectsMap;
        }

        if (listRecordNames == null || listRecordNames.isEmpty()) {
            System.debug('Object Name cannot be null!');
            return sObjectsMap;
        }

        // Get the list of field name for the object.
        List<String> fieldNames = getFieldNamesForObject(objectName);

        // Perform the actual query and put the results in the Map that is returned.
        String query = 'SELECT ' + String.join(fieldNames, ', ');
        query += ' FROM ' + objectName;
        query += ' WHERE Name =: listRecordNames';
        List<sObject> sObjectList = Database.query(query);
        for (SObject sObj : sObjectList){
            sObjectsMap.put((String) sObj.get('Name'), sObj);
        }

        return sObjectsMap;
    }

    /**
     * Returns a List of all field names (API names) for a given object name.
     **/
    public static List<String> getFieldNamesForObject(String objectName) {

        // Get the DescribeSObjectResult for the given object name.
        List<String> listObjectNames = new List<String> {objectName};
        List<Schema.DescribeSobjectResult> listSObjectResults;
        try {
            listSObjectResults = Schema.describeSObjects(new List<String> {objectName});
        } catch(Exception e) {
            System.debug('Error describing object: ' + e.getMessage());
            return new List<String>();
        }

        Schema.DescribeSObjectResult describeSObject = listSObjectResults.get(0);

        // Get the list of field name for the object and add to the List to return.
        List<String> fieldNames = new List<String>();
        Map<String, Schema.SObjectField> fieldMap = describeSObject.fields.getMap();
        for(Schema.SObjectField sObjectField:fieldMap.values()) {
            fieldNames.add(sObjectField.getDescribe().getName());
        }

        return fieldNames;
    }

    public class PicklistOption{
        @AuraEnabled public String label; 
        @AuraEnabled public String value;
        public PicklistOption(String thisLabel, String thisValue){
            this.label = thisLabel; 
            this.value = thisValue;
        }
    }
}
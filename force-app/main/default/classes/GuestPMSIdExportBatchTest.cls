@isTest
private class GuestPMSIdExportBatchTest {

    @isTest
    static void testBatchExecution() {

        // Create parent Account
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        // Create test records (populate ALL required fields)
        List<GuestPMSId__c> testRecords = new List<GuestPMSId__c>();

        for (Integer i = 0; i < 5; i++) {
            testRecords.add(new GuestPMSId__c(
                Account__c   = acc.Id,
                ChildId__c   = 'CHILD' + i,
                CombineId__c = 'COMBINE' + i,
                ParentId__c  = 'PARENT' + i,
                UnifyId__c   = 'UNIFY' + i
            ));
        }
        insert testRecords;

        // Create CSV input file
        String csvContent = 'Id\n';
        for (GuestPMSId__c rec : testRecords) {
            csvContent += rec.Id + '\n';
        }

        ContentVersion cv = new ContentVersion();
        cv.Title = 'target_ids_test';
        cv.PathOnClient = 'target_ids_test.csv';
        cv.VersionData = Blob.valueOf(csvContent);
        cv.IsMajorVersion = true;
        insert cv;

        // Get ContentDocumentId
        cv = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ];

        Test.startTest();

        GuestPMSIdExportBatch batch = new GuestPMSIdExportBatch();
        batch.contentDocumentId = cv.ContentDocumentId;

        Database.executeBatch(batch, 200);

        Test.stopTest();

        // Verify output file
        List<ContentVersion> outputFiles = [
            SELECT Id, Title
            FROM ContentVersion
            WHERE Title LIKE 'GuestPMSId_Export_%'
        ];

        System.assert(outputFiles.size() > 0, 'No export file created');
    }
}
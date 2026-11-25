@isTest
private class DeleteDuplicateGuestPMSBatchTest {

    @testSetup
    static void setupData() {
        // Create test Account
        Account acc = new Account(LastName = 'Test Account');
        insert acc;

        // Create duplicate GuestPMSId records with all required fields
        List<GuestPMSId__c> guestPMSIds = new List<GuestPMSId__c>{
            new GuestPMSId__c(
                ChildId__c  = 'TEST001',
                CombineId__c = 'COMB001',
                ParentId__c  = 'PAR001',
                UnifyId__c   = 'UNI001',
                Account__c   = acc.Id
            ),
            new GuestPMSId__c(
                ChildId__c  = 'TEST001',
                CombineId__c = 'COMB002',
                ParentId__c  = 'PAR002',
                UnifyId__c   = 'UNI002',
                Account__c   = acc.Id
            ),
            new GuestPMSId__c(
                ChildId__c  = 'TEST002',
                CombineId__c = 'COMB003',
                ParentId__c  = 'PAR003',
                UnifyId__c   = 'UNI003',
                Account__c   = acc.Id
            ),
            new GuestPMSId__c(
                ChildId__c  = 'TEST002',
                CombineId__c = 'COMB004',
                ParentId__c  = 'PAR004',
                UnifyId__c   = 'UNI004',
                Account__c   = acc.Id
            ),
            new GuestPMSId__c(
                ChildId__c  = 'TEST002',
                CombineId__c = 'COMB005',
                ParentId__c  = 'PAR005',
                UnifyId__c   = 'UNI005',
                Account__c   = acc.Id
            )
        };
        insert guestPMSIds;
    }

    @isTest
static void testBatchDeletesDuplicates() {
    // Confirm 5 records exist before batch
    Integer beforeCount = [
        SELECT COUNT() FROM GuestPMSId__c
        WHERE ChildId__c IN ('TEST001', 'TEST002')
    ];
    System.assertEquals(5, beforeCount, 'Should have 5 records before batch');

    // Run batch — use larger batch size to process all in one execution
    Test.startTest();
    Database.executeBatch(new DeleteDuplicateGuestPMSBatch(), 200);
    Test.stopTest();

    // After batch — 1 per ChildId = 2 total
    Integer afterCount = [
        SELECT COUNT() FROM GuestPMSId__c
        WHERE ChildId__c IN ('TEST001', 'TEST002')
    ];
    System.assertEquals(2, afterCount, 'Should have 2 records after batch — 1 per ChildId');
}

    @isTest
    static void testBatchNoRecords() {
        // Delete all test data to simulate no duplicates
        delete [SELECT Id FROM GuestPMSId__c 
                WHERE ChildId__c IN ('TEST001', 'TEST002')];

        Test.startTest();
        Database.executeBatch(new DeleteDuplicateGuestPMSBatch(), 1);
        Test.stopTest();

        Integer afterCount = [
            SELECT COUNT() FROM GuestPMSId__c
            WHERE ChildId__c IN ('TEST001', 'TEST002')
        ];
        System.assertEquals(0, afterCount, 'Should have 0 records');
    }
}
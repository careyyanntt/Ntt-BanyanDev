global class DeleteDuplicateGuestPMSBatch
    implements Database.Batchable<AggregateResult> {

    global Iterable<AggregateResult> start(Database.BatchableContext bc) {
        return [
            SELECT ChildId__c
            FROM GuestPMSId__c
            WHERE ChildId__c != NULL
            GROUP BY ChildId__c
            HAVING COUNT(Id) > 1
        ];
    }

    global void execute(Database.BatchableContext bc,
                        List<AggregateResult> scope) {
        List<Id> toDelete = new List<Id>();
        for (AggregateResult ar : scope) {
            String cid = (String)ar.get('ChildId__c');
            List<GuestPMSId__c> recs = [
                SELECT Id FROM GuestPMSId__c
                WHERE ChildId__c = :cid
                ORDER BY LastModifiedDate DESC
            ];
            // Keep index 0 (most recent), delete the rest
            for (Integer i = 1; i < recs.size(); i++) {
                toDelete.add(recs[i].Id);
            }
        }
        if (!toDelete.isEmpty()) {
            delete [SELECT Id FROM GuestPMSId__c WHERE Id IN :toDelete];
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('DeleteDuplicateGuestPMSBatch complete');
    }
}
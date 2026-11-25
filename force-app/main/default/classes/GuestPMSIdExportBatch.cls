global class GuestPMSIdExportBatch implements Database.Batchable<SObject>, Database.Stateful {

    global String contentDocumentId = '069RA00000vaaiTYAQ';
    global Integer maxFileSize = 5000000; // ~5MB

    global String header = 'Id,Name,Account__c,ChildId__c,CombineId__c,IndividualId__c,'
                         + 'IsDeleted,OwnerId,ParentId__c,UnifyId__c,isPrimary__c,'
                         + 'CreatedById,CreatedDate,LastModifiedById,LastModifiedDate,SystemModstamp\n';

    global String csvBuffer = '';
    global Integer fileCount = 0;
    global List<String> fileIds = new List<String>();

    // START
    global Database.QueryLocator start(Database.BatchableContext bc) {

        ContentVersion cv = [
            SELECT VersionData
            FROM ContentVersion
            WHERE ContentDocumentId = :contentDocumentId
            AND IsLatest = true
            LIMIT 1
        ];

        String body = cv.VersionData.toString();
        body = body.replace('\r\n', '\n').replace('\r', '\n');

        List<String> lines = body.split('\n');
        Set<Id> ids = new Set<Id>();

        for (String line : lines) {
            line = line != null ? line.trim() : '';
            if (line.equalsIgnoreCase('Id') || line == '') continue;

            line = line.replaceAll('[^a-zA-Z0-9]', '');

            if (line.length() == 15 || line.length() == 18) {
                try { ids.add((Id)line); } catch (Exception e) {}
            }
        }

        return Database.getQueryLocator([
            SELECT Id, Name, Account__c, ChildId__c, CombineId__c,
                   IndividualId__c, IsDeleted, OwnerId, ParentId__c, UnifyId__c,
                   isPrimary__c, CreatedById, CreatedDate, LastModifiedById,
                   LastModifiedDate, SystemModstamp
            FROM GuestPMSId__c
            WHERE Id IN :ids
        ]);
    }

    // EXECUTE
    global void execute(Database.BatchableContext bc, List<SObject> scope) {

        List<GuestPMSId__c> records = (List<GuestPMSId__c>) scope;

        if (csvBuffer == '') {
            csvBuffer += header;
        }

        for (GuestPMSId__c rec : records) {

            String row =
                String.valueOf(rec.Id) + ',' +
                '"' + (rec.Name != null ? rec.Name.escapeCsv() : '') + '",' +
                (rec.Account__c != null ? String.valueOf(rec.Account__c) : '') + ',' +
                '"' + (rec.ChildId__c != null ? rec.ChildId__c.escapeCsv() : '') + '",' +
                '"' + (rec.CombineId__c != null ? rec.CombineId__c.escapeCsv() : '') + '",' +
                '"' + (rec.IndividualId__c != null ? rec.IndividualId__c.escapeCsv() : '') + '",' +
                String.valueOf(rec.IsDeleted) + ',' +
                (rec.OwnerId != null ? String.valueOf(rec.OwnerId) : '') + ',' +
                '"' + (rec.ParentId__c != null ? rec.ParentId__c.escapeCsv() : '') + '",' +
                '"' + (rec.UnifyId__c != null ? rec.UnifyId__c.escapeCsv() : '') + '",' +
                (rec.isPrimary__c != null ? String.valueOf(rec.isPrimary__c) : '') + ',' +
                (rec.CreatedById != null ? String.valueOf(rec.CreatedById) : '') + ',' +
                (rec.CreatedDate != null ? String.valueOf(rec.CreatedDate) : '') + ',' +
                (rec.LastModifiedById != null ? String.valueOf(rec.LastModifiedById) : '') + ',' +
                (rec.LastModifiedDate != null ? String.valueOf(rec.LastModifiedDate) : '') + ',' +
                (rec.SystemModstamp != null ? String.valueOf(rec.SystemModstamp) : '') +
                '\n';

            csvBuffer += row;
        }

        // Save file if too large
        if (csvBuffer.length() > maxFileSize) {
            saveFile();
        }
    }

    // FINISH
    global void finish(Database.BatchableContext bc) {

        if (csvBuffer != '') {
            saveFile();
        }

        System.debug('DONE. Files created: ' + fileCount);
        System.debug('File IDs: ' + fileIds);
    }

    // SAVE FILE
    global void saveFile() {

        fileCount++;

        ContentVersion cvOut = new ContentVersion();
        cvOut.Title = 'GuestPMSId_Export_' + fileCount + '_' + System.now().format('yyyyMMdd_HHmmss');
        cvOut.PathOnClient = 'GuestPMSId_Export_' + fileCount + '.csv';
        cvOut.VersionData = Blob.valueOf(csvBuffer);
        cvOut.IsMajorVersion = true;

        insert cvOut;

        Id docId = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cvOut.Id
        ].ContentDocumentId;

        fileIds.add(String.valueOf(docId));

        // Reset buffer
        csvBuffer = header;
    }
}
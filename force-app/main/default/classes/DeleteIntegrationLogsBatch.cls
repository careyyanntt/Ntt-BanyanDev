public with sharing class DeleteIntegrationLogsBatch implements Database.Batchable<sObject>, System.Schedulable, Database.Stateful {

    // Define the recipients for failure notifications (can be set to a specific email or a list of emails)
    private static final String[] NOTIFICATION_RECIPIENTS = new String[] {'Banyan.notification@china.nttdata.com'};

    // Instance variable to track total deleted records across batches
    @TestVisible
    public Integer totalRecordsDeleted = 0;

    public void execute(System.SchedulableContext SC) {
        Database.executeBatch(new DeleteIntegrationLogsBatch(), 1000);
    }

    public Database.QueryLocator start(Database.BatchableContext BC){
        System.debug('Batch job of deleting integration logs is starting');
        String query = 'SELECT Id FROM IntegrationLog__c';
        if(!Test.isRunningTest()) query += ' WHERE CreatedDate < N_DAYS_AGO:30';
        return Database.getQueryLocator(query);
    }
    public void execute(Database.BatchableContext BC, List<IntegrationLog__c> scope){
        if(!scope.isEmpty()) {
            this.totalRecordsDeleted += scope.size();
            delete scope;
            Database.emptyRecycleBin(scope);
        }
    }

    public void finish(Database.BatchableContext BC){
        System.debug('Batch job of deleting integration logs is completed.');

        // 1. Query the status of the current asynchronous job
        AsyncApexJob job = [SELECT Id, Status, NumberOfErrors, JobItemsProcessed, 
                            TotalJobItems, CreatedBy.Email, ExtendedStatus 
                            FROM AsyncApexJob WHERE Id = :BC.getJobId()];

        // 2. Trigger notification if any errors occurred during execution
        if (job.NumberOfErrors > 0) {
            sendFailureNotification(job);
        } else {
            sendSuccessNotification(job);
        }
    }

    @TestVisible
    private void sendSuccessNotification(AsyncApexJob job) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(NOTIFICATION_RECIPIENTS);
        mail.setSubject('[Success] Salesforce DeleteIntegrationLogsBatch Job Completed');
        
        String body = 'Hello,\n\n' +
                      'The scheduled batch job "DeleteIntegrationLogsBatch" has completed successfully.\n\n' +
                      ' [Job Summary]:\n' +
                      ' - Job ID: ' + job.Id + '\n' +
                      ' - Status: ' + job.Status + '\n' +
                      ' - Total Batches Processed: ' + job.TotalJobItems + '\n' +
                      ' - Total Records Deleted: ' + this.totalRecordsDeleted + '\n\n' +
                      'No further action is required.';
                      
        mail.setPlainTextBody(body);
        
        if(!Test.isRunningTest()) {
            Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
        }
    }

    @TestVisible
    private void sendFailureNotification(AsyncApexJob job) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        
        // Send email to the user who submitted/scheduled the job
        mail.setToAddresses(NOTIFICATION_RECIPIENTS);
        
        // Set email subject
        mail.setSubject('[Alert] Salesforce DeleteIntegrationLogsBatch Job Failed');
        
        // Construct email body
        String body = 'Hello,\n\n' +
                      'The scheduled batch job "DeleteIntegrationLogsBatch" encountered errors during execution.\n\n' +
                      ' [Job Details]:\n' +
                      ' - Job ID: ' + job.Id + '\n' +
                      ' - Status: ' + job.Status + '\n' +
                      ' - Total Batches: ' + job.TotalJobItems + '\n' +
                      ' - Failed Batches: ' + job.NumberOfErrors + '\n' +
                      ' - Error Message: ' + job.ExtendedStatus + '\n\n' +
                      'Please log into Salesforce and check Apex Jobs for more details.';
                      
        mail.setPlainTextBody(body);
        
        // Send the email (suppressed during unit test runs to avoid standard limits)
        if(!Test.isRunningTest()) {
            Messaging.sendEmail(new Messaging.SingleEmailMessage[] { mail });
        }
    }
}
/** 
  * @description: Batchable class to retry voucher delivery notifications for failed records.
  * @parameter:
  *     voucherIds: Set of voucher Ids to retry
  *     attempt:    Retry attempt number (incremented from parent)
  * @response:
  *     success: Enqueues VoucherDeliveryQueueable for the same set of Ids.
  *     error:   Failures are handled within VoucherDeliveryQueueable (email, etc.).
  * @modification history:
  * Date         Author                          Description
  * -----------  ------------------------------  -----------------------------------------------
  * 20260525     NTT DATA                        init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - Scheduled by VoucherDeliveryQueueable when retry needed:
  *   System.scheduleBatch(new VoucherRetryBatch(failVoucherIds, attempt+1), jobName, 2, 100);
  * 
  * @notes: 
  * - The batch executes in a single transaction (scope includes all voucherIds) to avoid splitting the set.
  * - Immediately enqueues VoucherDeliveryQueueable with same voucherIds and incremented attempt.
  * - Useful to bypass governor limits on queueable chaining depth by using batch as a wrapper.
  */
  global class VoucherRetryBatch implements Database.Batchable<SObject> {
    private Set<Id> voucherIds;
    private Integer attempt;
    
    public VoucherRetryBatch(Set<Id> ids, Integer attempt) {
        this.voucherIds = ids;
        this.attempt = attempt;
    }
    
    global Database.QueryLocator start(Database.BatchableContext BC) {
        return Database.getQueryLocator([SELECT Id FROM Voucher WHERE Id IN :voucherIds]);
    }
    
    global void execute(Database.BatchableContext BC, List<Voucher> scope) {
        System.debug('=== VoucherRetryBatch execute START, attempt=' + attempt + ', record count=' + scope.size());
        System.enqueueJob(new VoucherDeliveryQueueable(voucherIds, attempt));
        System.debug('=== VoucherRetryBatch execute END');
    }
    
    global void finish(Database.BatchableContext BC) {}
}
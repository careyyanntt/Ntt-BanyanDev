/** 
  * @description: Queueable job to process voucher delivery notifications to WeChat Mini Program.
  * @parameter:
  *     voucherIds: Set of voucher Ids to process
  *     attempt:    Current retry attempt number (0-based)
  * @response:
  *     success: Vouchers with Is_Synced_To_WMP__c set to true upon successful notification.
  *     error:    On failure, retries up to MAX_ATTEMPTS (3) or sends failure email.
  * @modification history:
  * Date         Author                          Description
  * -----------  ------------------------------  -----------------------------------------------
  * 20260525     NTT DATA                        init for WeChat Mini Program integration project
  * 
  * @usage: 
  * - Enqueue directly: System.enqueueJob(new VoucherDeliveryQueueable(voucherIdSet, 0));
  * - Scheduled via VoucherRetryBatch or DelayedRetryScheduler for retries.
  * 
  * @notes: 
  * - Only processes vouchers with Status='Issued', Is_Synced_To_WMP__c=false, and CreatedDate >= WMP_Release_Date__c (from custom metadata).
  * - Batches API requests in groups of 100 mobiles per call.
  * - Failed notifications are retried up to 3 times using batchable + queueable chaining.
  * - Sends email alert if final retry fails.
  */
  global with sharing class VoucherDeliveryQueueable implements Queueable, Database.AllowsCallouts {
    private Set<Id> voucherIds;
    private Integer attempt;
    private Datetime crtDate = Datetime.newInstance(2026,7,15,0,0,0);
    private String NOTIFY_EMAIL = System.Label.WMP_NOTIFY_EMAIL;
    private static final Integer MAX_ATTEMPTS = 3;
    
    public VoucherDeliveryQueueable(Set<Id> ids, Integer attempt) {
        this.voucherIds = ids;
        this.attempt = attempt;
    }
    
    public void execute(QueueableContext ctx) {
        System_Parameter__mdt params = System_Parameter__mdt.getInstance('Default');    
        // DateTime myDateTime = DateTime.newInstance(params.WMP_Release_Date__c, myTime);
        crtDate = params.WMP_Voucher_Notification_Date__c;
 
        List<Voucher> vouchers = [
            SELECT Id, VoucherDefinitionId, LoyaltyProgramMember.Contact.MobilePhone
            FROM Voucher
            WHERE Id IN :voucherIds
              AND Is_Synced_To_WMP__c = false AND LoyaltyProgramMember.Contact.MobilePhone != null
              AND Status = 'Issued' AND CreatedDate >= :crtDate
        ];
        if (vouchers.isEmpty()) return;
        
        Map<String, Map<Id, Integer>> mobileToDefMap = new Map<String, Map<Id, Integer>>();
        for (Voucher v : vouchers) {
            String mobile = v.LoyaltyProgramMember?.Contact?.MobilePhone;
            if (String.isBlank(mobile)) continue;
            Id defId = v.VoucherDefinitionId;
            if (defId == null) continue;
            
            if (!mobileToDefMap.containsKey(mobile)) {
                mobileToDefMap.put(mobile, new Map<Id, Integer>());
            }
            Map<Id, Integer> defCountMap = mobileToDefMap.get(mobile);
            Integer currentCount = defCountMap.containsKey(defId) ? defCountMap.get(defId) : 0;
            defCountMap.put(defId, currentCount + 1);
        }
        
        List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> allRequests = new List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>();
        Map<String, Set<Id>> mobileToVoucherIds = new Map<String, Set<Id>>();
        
        for (String mobile : mobileToDefMap.keySet()) {
            VoucherNotificationAPIAuth.NotifyCouponDeliveredItem item = new VoucherNotificationAPIAuth.NotifyCouponDeliveredItem(mobile);
            Map<Id, Integer> defCountMap = mobileToDefMap.get(mobile);
            for (Id defId : defCountMap.keySet()) {
                String code = String.valueOf(defId);
                item.couponDetails.add(new VoucherNotificationAPIAuth.NotifyCouponDeliveredCouponItem(code, defCountMap.get(defId)));
            }
            allRequests.add(item);

            Set<Id> idsForMobile = new Set<Id>();
            for (Voucher v : vouchers) {
                String vMobile = v.LoyaltyProgramMember?.Contact?.MobilePhone;
                if (mobile.equals(vMobile)) {
                    idsForMobile.add(v.Id);
                }
            }
            mobileToVoucherIds.put(mobile, idsForMobile);
        }
        
        String token;
        try {
            token = VoucherNotificationAPIAuth.getAccessToken();
        } catch (Exception e) {
            handleTokenFailure(vouchers, e.getMessage());
            return;
        }
        
        List<List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>> apiBatches = new List<List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>>();
        Integer batchSize = 100;
        Integer total = allRequests.size();
        for (Integer i = 0; i < total; i += batchSize) {
            Integer endLenth = Math.min(i + batchSize, total);
            List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> subBatch = new List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem>();
            for (Integer j = i; j < endLenth; j++) {
                subBatch.add(allRequests[j]);
            }
            apiBatches.add(subBatch);
        }
        
        Set<String> successMobiles = new Set<String>();
        Set<String> failMobiles = new Set<String>();
        
        for (List<VoucherNotificationAPIAuth.NotifyCouponDeliveredItem> batch : apiBatches) {
            Set<String> mobilesInBatch = new Set<String>();
            for (VoucherNotificationAPIAuth.NotifyCouponDeliveredItem item : batch) {
                mobilesInBatch.add(item.mobile);
            }
            try {
                VoucherNotificationAPIAuth.sendVoucherDeliveredNotification(batch, token);
                successMobiles.addAll(mobilesInBatch);
            } catch (Exception e) {
                failMobiles.addAll(mobilesInBatch);
            }
        }
        
        if (!successMobiles.isEmpty()) {
            Set<Id> successVoucherIds = new Set<Id>();
            for (String mobile : successMobiles) {
                if (mobileToVoucherIds.containsKey(mobile)) {
                    successVoucherIds.addAll(mobileToVoucherIds.get(mobile));
                }
            }
            if (!successVoucherIds.isEmpty()) {
                List<Voucher> toUpdate = new List<Voucher>();
                for (Id vid : successVoucherIds) {
                    toUpdate.add(new Voucher(Id = vid, Is_Synced_To_WMP__c = true));
                }
                update toUpdate;
            }
        }
        
        if (!failMobiles.isEmpty()) {
            Set<Id> failVoucherIds = new Set<Id>();
            for (String mobile : failMobiles) {
                if (mobileToVoucherIds.containsKey(mobile)) {
                    failVoucherIds.addAll(mobileToVoucherIds.get(mobile));
                }
            }
            
            if (attempt + 1 < MAX_ATTEMPTS) {
                // scheduleRetry(failVoucherIds, attempt + 1);
                String jobName = 'VoucherRetry_' + DateTime.now().getTime();
                System.scheduleBatch(new VoucherRetryBatch(failVoucherIds, attempt + 1), jobName, 2, 100);
            } else {
                sendFailureEmail(failVoucherIds, 'Voucher Delivered Notification Failed');
            }
        }
    }
    
    private void handleTokenFailure(List<Voucher> vouchers, String errorMsg) {
        Set<Id> allIds = new Map<Id, Voucher>(vouchers).keySet();
        if (attempt + 1 < MAX_ATTEMPTS) {
            // scheduleRetry(allIds, attempt + 1);
            // System.enqueueJob(new VoucherDeliveryQueueable(allIds, attempt + 1));
            String jobName = 'VoucherRetry_' + DateTime.now().getTime();
            System.scheduleBatch(new VoucherRetryBatch(allIds, attempt + 1), jobName, 2, 100);
        } else {
            sendFailureEmail(allIds, 'Get Token Failure');
        }
    }
    
    private void sendFailureEmail(Set<Id> recordIds, String extraMsg) {
        String idSample = '';
        Integer count = 0;
        for (Id vid : recordIds) {
            idSample += vid + ', ';
            count++;
            if (count >= 200) break;
        }

        try {
            EmailTemplate template = [SELECT Id, Subject, Body 
                                    FROM EmailTemplate 
                                    WHERE DeveloperName = 'Voucher_Delivery_Notification' 
                                    LIMIT 1];

            Map<String, String> replacements = new Map<String, String>{
                '{!count}'   => String.valueOf(recordIds.size()),
                '{!samples}' => idSample,
                '{!extra}'   => extraMsg
            };

            String subject = template.Subject;
            String body = template.Body;
            for (String key : replacements.keySet()) {
                // subject = subject.replace(key, replacements.get(key));
                body = body.replace(key, replacements.get(key));
            }

            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(new String[]{ NOTIFY_EMAIL });
            mail.setSubject(subject);
            mail.setPlainTextBody(body);
            Messaging.sendEmail(new Messaging.SingleEmailMessage[]{ mail });

        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Failed to send failure email: ' + e.getMessage());
        }
    }

    global void scheduleRetry(Set<Id> idsToRetry, Integer nextAttempt) {
        Datetime executeTime = Datetime.now().addMinutes(3);
        String cronExpr = String.format('{0} {1} {2} {3} {4} ?',
            new String[]{
                String.valueOf(executeTime.second()),
                String.valueOf(executeTime.minute()),
                String.valueOf(executeTime.hour()),
                String.valueOf(executeTime.day()),
                String.valueOf(executeTime.month())
            });
    
        String jobName = 'RetryVoucherDelivery_' + executeTime.getTime() + '_' + nextAttempt;
        try {
            System.schedule(jobName, cronExpr, new DelayedRetryScheduler(idsToRetry, nextAttempt));
            System.debug('Scheduled retry: ' + jobName + ' at ' + cronExpr);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Failed to schedule retry for attempt ' + nextAttempt + ': ' + e.getMessage());
            sendFailureEmail(idsToRetry, 'Schedule retry failed at attempt ' + nextAttempt + ': ' + e.getMessage());
        }
    }

    global class DelayedRetryScheduler implements Schedulable {
        private Set<Id> ids;
        private Integer attempt;
        public DelayedRetryScheduler(Set<Id> ids, Integer attempt) {
            this.ids = ids;
            this.attempt = attempt;
        }
        public void execute(SchedulableContext sc) {
            System.debug('Retry scheduler executed for attempt ' + attempt + ', ids: ' + ids);
            System.enqueueJob(new VoucherDeliveryQueueable(ids, attempt));
        }
    }
}
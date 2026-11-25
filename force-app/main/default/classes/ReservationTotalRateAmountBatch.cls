/** 
  * @description: One-time script to calculate Total_Rate_Amount__c
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260914     DigitalAlchemy                 init
  * 
  */
global class ReservationTotalRateAmountBatch implements Database.Batchable<sObject>, Database.Stateful {

    public String queryString = 'SELECT Id FROM Reservation__c WHERE Total_Rate_Amount__c = NULL';
    global ReservationTotalRateAmountBatch(String q) {
        this.queryString = q;
    }

    global ReservationTotalRateAmountBatch() {
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {

        // return Database.getQueryLocator([
        //     SELECT Id, Total_Rate_Amount__c,
        //         (SELECT Id, Total_Rate_Before_Tax__c FROM Reservation_Line_Items__r)
        //     FROM Reservation__c
        //     WHERE Total_Rate_Amount__c = NULL
        // ]);
        return Database.getQueryLocator(queryString);
    }

    global void execute(Database.BatchableContext bc, List<Reservation__c> scope) {
        Set<Id> reservationIds = new Set<Id>();
        for(Reservation__c res : scope) {
            reservationIds.add(res.Id);
        }

        List<Reservation__c> updateResList = new List<Reservation__c>();
        for(Reservation__c res : [SELECT Id, Total_Rate_Amount__c,
                                    (SELECT Id, Total_Rate_Before_Tax__c FROM Reservation_Line_Items__r)
                                    FROM Reservation__c
                                    WHERE Id IN: reservationIds]) {
            Decimal totalSum = 0;
            for(Reservation_Line_Item__c line : res.Reservation_Line_Items__r) {
                if(line.Total_Rate_Before_Tax__c != null) {
                    totalSum += line.Total_Rate_Before_Tax__c;
                }
            }
            res.Total_Rate_Amount__c = totalSum;
            updateResList.add(res);
        }

        if(!updateResList.isEmpty()) {
            TriggerActivation.getInstance().isRunTrigger = false;
            // 生产环境建议改为false，部分失败不整批回滚
            Database.update(updateResList, true);
            System.debug('Updated count: ' + updateResList.size());
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('Batch job completed');
    }
}
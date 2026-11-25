global class AccountNewYearEvaluationBatch implements System.Schedulable, Database.Batchable<sObject>, Database.Stateful {

    public void execute(System.SchedulableContext SC) {
        Database.executeBatch(new AccountNewYearEvaluationBatch(), 1000);
    }

    global AccountNewYearEvaluationBatch() {}

    global Database.QueryLocator start(Database.BatchableContext BC) {
        return Database.getQueryLocator(
            [Select Id, ContactId, Contact.AccountId From LoyaltyProgramMember]
        );
    }
    
    global void execute(Database.BatchableContext BC, List<LoyaltyProgramMember> scope) {
        this.execute(scope);
    }
    @TestVisible 
    private void execute(List<LoyaltyProgramMember> members){
        List<Account> accountToUpdates = new List<Account>();
        Set<Id> accountIds = new Set<Id>();
        for(LoyaltyProgramMember member :members){
            accountIds.add(member.Contact.AccountId);
        }
        Date firstdayLastYear =  Date.newInstance(System.today().year()-1, 1,1);
        List<Reservation__c> reservations = ReservationSelector.selectQualifyReservationByAccountIdAndDate(accountIds , firstdayLastYear);

        Map<Id, List<Reservation__c>> reservationByAccount =new Map<Id, List<Reservation__c>>();
        // put by map
        for(Reservation__c eachStay :reservations){
            if(reservationByAccount.containsKey(eachStay.Guest__c)){
                reservationByAccount.get(eachStay.Guest__c).add(eachStay);
            }else{
                reservationByAccount.put(eachStay.Guest__c, new List<Reservation__C>{
                    eachStay
                });
            }
        }
        Integer thisYear = System.today().year();
        Integer lastYear = System.today().year()-1;
        for(Id accountId : accountIds){
            Decimal totalStay   = 0;
            Decimal totalSpend  = 0;
            Decimal totalStayLastYear = 0;
            Decimal totalSpendLastYear = 0;
            for(Reservation__c eachStay :reservationByAccount.containsKey(accountId)?reservationByAccount.get(accountId) : new List<Reservation__c>()){
                if(eachStay.Arrival_Date__c.year() == thisYear){
                    totalStay = totalStay+ eachStay.NoOfNightsVerified__c;
                    totalSpend = totalSpend+ eachStay.TotalUSDVerified__c;
                }else if(eachStay.Arrival_Date__c.year() == lastyear){
                    totalStayLastYear = totalStay+ eachStay.NoOfNightsVerified__c;
                    totalSpendLastYear = totalSpend+ eachStay.TotalUSDVerified__c;
                }
            }
            accountToUpdates.add(new Account(
                Id = accountId, 
                Spend_Amount__c = totalSpend, 
                Number_of_Stays__c = totalStay, 
                Number_of_Stays_Last_Year__c = totalStayLastYear,
                Spend_Amount_Last_Year__c = totalSpendLastYear
            )); 
        }
        if(!accountToUpdates.isEmpty()) update accountToUpdates;
    }
    
    global void finish(Database.BatchableContext BC) {}

}
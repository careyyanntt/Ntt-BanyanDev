public class ContactControlGroupBatch implements Database.Batchable<sObject>, Database.Stateful{
    @TestVisible
    private Integer percentControlGroup = 5;
    private Date specificDate;

    private Date startDate; 
    private Date endDate;
    public ContactControlGroupBatch() {
        // no specify = all 
    }
    public ContactControlGroupBatch(Date specific_date){
        // specifiy date = daily
        this.specificDate = specific_date; 
    }
    public ContactControlGroupBatch(Date start_date, Date end_date){
        // specifiy range = fix data 
        this.startDate = start_date;
        this.endDate = end_date;
    }
    public Database.QueryLocator start(Database.BatchableContext BC) {
        String soql = 'SELECT ID, ControlGroup__c FROM Contact';
        String whereCondition = '';
        if(this.specificDate != null){
            whereCondition = String.format('WHERE CreatedDate >={0}', new List<String>{
                DateUtil.toDateTimeFormat(this.specificDate)
            });
        }else if(this.startDate!=null && this.endDate != null){
            whereCondition = String.format('WHERE CreatedDate >= {0} and CreatedDate < {1}', new List<String>{
                DateUtil.toDateTimeFormat(this.startDate),
                DateUtil.toDateTimeFormat(this.endDate)
            });
        }
        System.debug('SOQL : '+String.format('{0} {1}', new List<String>{
            soql, 
            whereCondition
        }));
        return Database.getQueryLocator(String.format('{0} {1}', new List<String>{
            soql, 
            whereCondition
        }));
    }
    public void execute(Database.BatchableContext BC, List<Contact> scope) {
        this.execute(scope);
    }

    @TestVisible 
    private void execute(List<Contact> Contacts){
        Integer modContact = Math.round(100/this.percentControlGroup);
        Integer randInt = Math.round(Math.random() * (modContact));
        Integer counter = 0;
        for(Contact eachContact:Contacts){
            eachContact.ControlGroup__c = randInt == counter; 
            if(counter == modContact ) counter = 0;
            else counter = counter+1;
        }
        if(!System.Test.isRunningTest()) update Contacts;
    }
    public void finish(Database.BatchableContext BC) {}


}
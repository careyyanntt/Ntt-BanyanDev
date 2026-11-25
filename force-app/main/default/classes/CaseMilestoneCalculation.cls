public without sharing class CaseMilestoneCalculation implements Support.MilestoneTriggerTimeCalculator  {
    public static final Integer MINUTES_IN_HOUR = 60;



    public Integer calculateMilestoneTriggerTime(String caseId, String milestoneTypeId){
        Case thisCase = [SELECT Id, Type, SubType__c, Priority FROM Case WHERE Id=:caseId];
        String key = String.format('{0}_{1}_{2}', new List<String>{
                            thisCase.Type, 
                            thisCase.SubType__c, 
                            thisCase.Priority
                        });
        System.debug('KEY :'+key);
        List<CaseSLAConfig__c> configs = [SELECT Key__c, SLAMinutes__c FROM CaseSLAConfig__c WHERE Key__c =:key ];
        if(!configs.isEmpty()) return Integer.valueOf(configs.get(0).SLAMinutes__c);
        return MINUTES_IN_HOUR*1;
    }
}
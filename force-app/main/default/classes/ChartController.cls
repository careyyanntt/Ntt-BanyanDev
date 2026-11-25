public with sharing class ChartController {
    @AuraEnabled
    public static MonthlyCount getEnrollmentByProperty(){
        User currentUser = UserSelector.selectUserInfoById(UserInfo.getUserId());
        Integer currentYear = System.Today().year();

        List<AggregateResult> aggResult = ChartSelector.selectEnrollmentByPropertyId(currentUser.Hotel_Id__c, currentYear);

        MonthlyCount report = transformAggregateResult(aggResult, currentYear);
        report.propertyName = currentUser.Hotel_Id__c;
        return report;
    }
    @AuraEnabled
    public static MonthlyCount getTierChangeByProperty(){
        User currentUser = UserSelector.selectUserInfoById(UserInfo.getUserId());
        Integer currentYear = System.Today().year();

        List<AggregateResult> aggResult = ChartSelector.selectTierChangeByProperty(currentUser.Hotel_Id__c, currentYear);

        MonthlyCount report = transformAggregateResult(aggResult, currentYear);
        report.propertyName = currentUser.Hotel_Id__c;
        // return report;
        return getMock();
    }

    private static MonthlyCount transformAggregateResult(List<AggregateResult> aggResult,Integer scopeYear){
        MonthlyCount chart = new MonthlyCount();
        List<Integer> months = new List<Integer>{1,2,3,4,5,6,7,8,9,10,11,12};

        // transform to map 
        Map<String, Integer> aggByYearMonth = new Map<String,Integer>();
        for(AggregateResult agg :aggResult){
            String key = String.format('{0}_{1}',new List<String>{String.valueOf(agg.get('year') ),String.valueOf(agg.get('month') ) });
            aggByYearMonth.put(key, Integer.valueOf(agg.get('total')));
        }

        // create this year 
        chart.thisYear = scopeYear;
        chart.thisYearCount = new List<Integer>();
        for(Integer month :months){
            String key = String.format('{0}_{1}',new List<String>{String.valueOf(scopeYear),String.valueOf(month)});
            Integer count = aggByYearMonth.get(key);
            chart.thisYearCount.add( count!=null?count:0 );
        }
        // create last year 
        chart.lastYear = scopeYear-1;
        chart.lastYearCount = new List<Integer>();
        for(Integer month :months){
            String key = String.format('{0}_{1}',new List<String>{String.valueOf(chart.lastYear),String.valueOf(month)});
            Integer count = aggByYearMonth.get(key);
            chart.lastYearCount.add( count!=null?count:0 );
        }

        return chart;
    }
    @AuraEnabled 
    public static List<AggregateResult> getEnrollmentByPropertyMTD(Integer row_limit){
        return LoyaltyMembershipSelector.getEnrollmentByPropertyMTD(row_limit);
    }

    private static MonthlyCount getMock(){
        MonthlyCount chart = new MonthlyCount();
        chart.lastYearCount = new List<Integer>();
        for(Integer i=0;i<12;i++){
            chart.lastYearCount.add( Integer.valueOf(Math.random() * 200 ));
        }
        chart.lastYear = 2024;
        chart.thisYearCount = new List<Integer>();
        for(Integer i=0;i<12;i++){
            chart.thisYearCount.add(Integer.valueOf(Math.random() * 200 ));
        }
        chart.thisYear = 2025;
        return chart;
    }
    

    public class MonthlyCount{
        @AuraEnabled public List<Integer> thisYearCount {get;set;}
        @AuraEnabled public List<Integer> lastYearCount {get;set;}
        @AuraEnabled public Integer lastYear {get;set;}
        @AuraEnabled public Integer thisYear {get;set;}
        @AuraEnabled public String propertyName {get;set;}
    }
}
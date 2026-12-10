public without sharing class ChartController {
    private static String getEffectiveHotelId(String passedHotelId) {
        User thisUser = [SELECT Profile.Name, Hotel_Id__c FROM User WHERE Id = :UserInfo.getUserId()];
        Boolean canSelect = false;
        String hqProfileName = '';
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            hqProfileName = params[0].HQ_Profile_Name__c;
        }

        if (String.isNotBlank(hqProfileName)) {
            List<String> hqProfiles = hqProfileName.split(';');
            for (String p : hqProfiles) {
                if (p.trim().equalsIgnoreCase(thisUser.Profile.Name.trim())) {
                    canSelect = true;
                    break;
                }
            }
        }
        
        if (canSelect && String.isNotBlank(passedHotelId)) {
            return passedHotelId;
        }
        return thisUser.Hotel_Id__c;
    }

    @AuraEnabled
    public static MonthlyCount getEnrollmentByProperty(String passedHotelId){ 
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        Integer currentYear = System.Today().year();

        List<AggregateResult> aggResult = ChartSelector.selectEnrollmentByPropertyId(finalHotelId, currentYear);

        MonthlyCount report = transformAggregateResult(aggResult, currentYear);
        report.propertyName = finalHotelId;

        Decimal yearly = getYearlyTarget(finalHotelId, currentYear);
        if (yearly != null) {
            report.yearlyTarget  = yearly;
            report.monthlyTarget = (yearly / 12).setScale(2);   
        }
        return report;
    }

    private static Decimal getYearlyTarget(String hotelId, Integer year){
        List<Hotel_Target__c> targets = [
            SELECT Target__c
            FROM Hotel_Target__c
            WHERE Hotel_ID__c = :hotelId
            AND Year__c      = :year
            LIMIT 1
        ];
        if (targets.isEmpty() || targets[0].Target__c == null) {
            return null;
        }
        return targets[0].Target__c;
    }

       @AuraEnabled
    public static Map<String, Object> getRegionFilters(String passedHotelId) {
        Map<String, Object> result = new Map<String, Object>();
        User thisUser = [SELECT Profile.Name, Hotel_Id__c FROM User WHERE Id = :UserInfo.getUserId()];

        Boolean isAdmin = false;
        String hqProfileName = '';
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            hqProfileName = params[0].HQ_Profile_Name__c;
        }
        if (String.isNotBlank(hqProfileName)) {
            List<String> hqProfiles = hqProfileName.split(';');
            for (String p : hqProfiles) {
                if (p.trim().equalsIgnoreCase(thisUser.Profile.Name.trim())) {
                    isAdmin = true;
                    break;
                }
            }
        }
        
       String finalHotelId = String.isNotBlank(passedHotelId) && passedHotelId != 'All' ? passedHotelId : thisUser.Hotel_Id__c;
        String defaultRegion = 'All';
        
        if (String.isNotBlank(finalHotelId)) {
            List<Property__c> props = [SELECT Region_Code__c FROM Property__c WHERE Hotel_Id__c = :finalHotelId LIMIT 1];
            if (!props.isEmpty() && String.isNotBlank(props[0].Region_Code__c)) {
                defaultRegion = props[0].Region_Code__c;
            }
        }
        
        List<Map<String, String>> options = new List<Map<String, String>>();
        if (isAdmin) {
            options.add(new Map<String, String>{'label' => 'All', 'value' => 'All'});
            List<AggregateResult> allRegions = [SELECT Region_Code__c FROM Property__c group by Region_Code__c];
            for (AggregateResult r : allRegions) {
                String rCode = String.valueOf(r.get('Region_Code__c'));
                if (String.isNotBlank(rCode) && rCode != 'All') {
                    options.add(new Map<String, String>{'label' => rCode, 'value' => rCode});
                }
            }
        } else {
            if (defaultRegion != 'All') {
                options.add(new Map<String, String>{'label' => defaultRegion, 'value' => defaultRegion});
            } else {
                options.add(new Map<String, String>{'label' => 'All', 'value' => 'All'});
            }
        }
        
        result.put('isAdmin', isAdmin);
        result.put('options', options);
        result.put('defaultRegion', defaultRegion);
        return result;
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
    public static List<AggregateResult> getEnrollmentByPropertyMTD(Integer row_limit, String region, String passedHotelId){
        User thisUser = [SELECT Profile.Name, Hotel_Id__c FROM User WHERE Id = :UserInfo.getUserId()];
        Boolean isAdmin = false;
        String hqProfileName = '';
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            hqProfileName = params[0].HQ_Profile_Name__c;
        }
        if (String.isNotBlank(hqProfileName)) {
            List<String> hqProfiles = hqProfileName.split(';');
            for (String p : hqProfiles) {
                if (p.trim().equalsIgnoreCase(thisUser.Profile.Name.trim())) {
                    isAdmin = true;
                    break;
                }
            }
        }

        String finalRegion = region;
        if (!isAdmin) {
            String finalHotelId = String.isNotBlank(passedHotelId) ? passedHotelId : thisUser.Hotel_Id__c;
            List<Property__c> props = [SELECT Region_Code__c FROM Property__c WHERE Hotel_Id__c = :finalHotelId LIMIT 1];
            finalRegion = (!props.isEmpty() && String.isNotBlank(props[0].Region_Code__c)) ? props[0].Region_Code__c : null;
        } 
        
        return LoyaltyMembershipSelector.getEnrollmentByPropertyMTD(row_limit, finalRegion);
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
    
    @AuraEnabled
    public static Map<String, Object> getVoucherDashboardData(String passedHotelId, Date startDate, Date endDate) {
        Map<String, Object> result = new Map<String, Object>();

        String finalHotelId = getEffectiveHotelId(passedHotelId);
        
        if (finalHotelId == 'All') {
            finalHotelId = null;
        }
        
        if (startDate == null) startDate = Date.today().toStartOfMonth();
        if (endDate == null) endDate = Date.today();

        DateTime startDateTime = startDate;
        DateTime endDateTime = DateTime.newInstance(endDate.year(), endDate.month(), endDate.day(), 23, 59, 59);

        String categoryQuery = 'SELECT VoucherDefinition.Category__c category, Count(Id) total ' +
                               'FROM Voucher ' +
                               'WHERE Status = \'Redeemed\' ' +
                               'AND RedeemedDate__c >= :startDateTime AND RedeemedDate__c <= :endDateTime ';
        if (String.isNotBlank(finalHotelId)) {
            categoryQuery += ' AND RedeemedProperty__r.Hotel_Id__c = :finalHotelId ';
        }
        categoryQuery += ' GROUP BY VoucherDefinition.Category__c';
        result.put('categoryData', Database.query(categoryQuery));

        String dailyQuery = 'SELECT DAY_ONLY(convertTimezone(RedeemedDate__c)) redeemDay, Count(Id) total ' +
                            'FROM Voucher ' +
                            'WHERE Status = \'Redeemed\' ' +
                            'AND RedeemedDate__c >= :startDateTime AND RedeemedDate__c <= :endDateTime ';
        if (String.isNotBlank(finalHotelId)) {
            dailyQuery += ' AND RedeemedProperty__r.Hotel_Id__c = :finalHotelId ';
        }
        dailyQuery += ' GROUP BY DAY_ONLY(convertTimezone(RedeemedDate__c)) ORDER BY DAY_ONLY(convertTimezone(RedeemedDate__c))';
        result.put('dailyData', Database.query(dailyQuery));

        String perkQuery = 'SELECT VoucherDefinition.Name vName, Status, Count(Id) total ' +
                           'FROM Voucher ' +
                           'WHERE VoucherDefinition.Category__c = \'Instant Perk\' ' +
                           'AND Reservation__r.Arrival_Date__c >= :startDate AND Reservation__r.Arrival_Date__c <= :endDate ';
        if (String.isNotBlank(finalHotelId)) {
            perkQuery += ' AND RedeemedProperty__r.Hotel_Id__c = :finalHotelId ';
        }
        perkQuery += ' GROUP BY VoucherDefinition.Name, Status';
        
        List<AggregateResult> rawPerkData = Database.query(perkQuery);
        result.put('instantPerkData', formatPerkData(rawPerkData));

        return result;
    }

    private static List<Map<String, Object>> formatPerkData(List<AggregateResult> rawData) {
        // Map<VoucherName, Map<Status, Count>>
        Map<String, Map<String, Integer>> perkMap = new Map<String, Map<String, Integer>>();

        for (AggregateResult ar : rawData) {
            String vName = (String) ar.get('vName');
            String vStatus = (String) ar.get('Status');
            Integer count = (Integer) ar.get('total');
            
            if (!perkMap.containsKey(vName)) {
                perkMap.put(vName, new Map<String, Integer>{
                    'Issued' => 0, 
                    'Redeemed' => 0, 
                    'Expired' => 0, 
                    'Cancelled' => 0
                });
            }

            Map<String, Integer> statusMap = perkMap.get(vName);
            if (statusMap.containsKey(vStatus)) {
                statusMap.put(vStatus, statusMap.get(vStatus) + (count != null ? count : 0));
            }
        }

        List<Map<String, Object>> resultList = new List<Map<String, Object>>();
        
        List<String> sortedPerkNames = new List<String>(perkMap.keySet());
        sortedPerkNames.sort();

        for(String pName : sortedPerkNames) {
            Map<String, Integer> stats = perkMap.get(pName);
            Integer total = 0;
            for(Integer val : stats.values()) { 
                total += val; 
            }
            
            resultList.add(new Map<String, Object>{
                'perkName' => pName,
                'issued' => stats.get('Issued'),
                'redeemed' => stats.get('Redeemed'),
                'expired' => stats.get('Expired'),
                'cancelled' => stats.get('Cancelled'),
                'total' => total
            });
        }
        return resultList;
    }

    public class MonthlyCount{
        @AuraEnabled public List<Integer> thisYearCount {get;set;}
        @AuraEnabled public List<Integer> lastYearCount {get;set;}
        @AuraEnabled public Integer lastYear {get;set;}
        @AuraEnabled public Integer thisYear {get;set;}
        @AuraEnabled public String propertyName {get;set;}
        @AuraEnabled public Decimal monthlyTarget {get;set;}   
        @AuraEnabled public Decimal yearlyTarget  {get;set;}   
    }
}
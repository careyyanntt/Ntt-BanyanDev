public without sharing class EmployeeWidgetController {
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
    public static WidgetReport getAllGuestArrivalToday(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        List<Reservation__c> reservations = ReservationSelector.selectReservationTodayByHotelId(finalHotelId);

        WidgetReport report = new WidgetReport();
        report.value = reservations.size();
        report.reportName = 'All Guest arrivals today';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getAllMemberArrivalToday(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        List<Reservation__c> reservations = ReservationSelector.selectMemberReservationTodayByHotelId(finalHotelId);

        WidgetReport report = new WidgetReport();
        report.value = reservations.size();
        report.reportName = 'Member arrivals today';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getPropertySignupMTD(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(finalHotelId, System.today().toStartOfMonth());
        Integer total = 0;
        if(!result.isEmpty()) total = Integer.valueOf(result.get(0).get('total'));
        WidgetReport report = new WidgetReport();
        report.value = total;
        report.reportName = 'Property Signups MTD';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getPropertySignupYTD(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        Date today = System.today();
        Integer currentYear = today.year();
        Date firstDayOfYear = Date.newInstance(currentYear, 1, 1);
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(finalHotelId, firstDayOfYear);
        Integer total = 0;
        if(!result.isEmpty()) total = Integer.valueOf(result.get(0).get('total'));

        WidgetReport report = new WidgetReport();
        report.value = total;
        report.reportName = 'Property Signups YTD';
        return report;
    }

    @AuraEnabled
    public static WidgetReport getEnrollmentOppMTD(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        Date firstDayOfMonth = System.today().toStartOfMonth();
        Integer opp = 0;

        List<Reservation__c> reservations = ReservationSelector.selectReservationOppMTDByHotelId(finalHotelId, firstDayOfMonth);
        for(Reservation__c res : reservations) {
            if((res.Guest__r.WithBanyanMembershipNumber__c == null) || (res.Guest__r.WithBanyanMembershipNumber__c != null && res.Guest__r.withBanyanMembership__pr.RegisterDate__c >= res.Arrival_Date__c)){
                opp++;
            }
        }

        WidgetReport report = new WidgetReport();
        report.value = opp;
        report.reportName = 'Enrollment Opportunities MTD';
        return report;
    }

    @AuraEnabled
    public static WidgetReport getEnrollmentConversionRate(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        Date firstDayOfMonth = System.today().toStartOfMonth();
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(finalHotelId, firstDayOfMonth);
        Integer qe = 0;
        Integer opp = 0;
        if(!result.isEmpty()) qe = Integer.valueOf(result.get(0).get('total'));

        List<Reservation__c> reservations = ReservationSelector.selectMemberReservationTodayByHotelId(finalHotelId);
        for(Reservation__c res : reservations) {
            if((res.Guest__r.WithBanyanMembershipNumber__c == null) || (res.Guest__r.WithBanyanMembershipNumber__c != null && res.Guest__r.withBanyanMembership__pr.RegisterDate__c >= res.Arrival_Date__c)){
                opp++;
            }
        }

        Decimal rate = 0;
        if(opp > 0) {
            rate = (Decimal.valueOf(qe) / Decimal.valueOf(opp) * 100).setScale(1);
        }

        WidgetReport report = new WidgetReport();
        report.value = rate;
        report.reportName = 'Enrollment Conversion Rate';
        return report;
    }

    @AuraEnabled
    public static WidgetReport getEnrollmentTargetAchievement(String passedHotelId){
        String finalHotelId = getEffectiveHotelId(passedHotelId);
        Date firstDayOfMonth = System.today().toStartOfMonth();
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(finalHotelId, firstDayOfMonth);
        Integer qe = 0;
        Integer tar = 0;
        if(!result.isEmpty()) qe = Integer.valueOf(result.get(0).get('total'));

        Integer currentYear = System.Today().year();
        List<Hotel_Target__c> targets = [
            SELECT Target__c
            FROM Hotel_Target__c
            WHERE Hotel_ID__c = :finalHotelId
            AND Year__c      = :currentYear
            LIMIT 1
        ];

        if (!targets.isEmpty() && targets[0].Target__c != null) {
            tar = Integer.valueOf(targets[0].Target__c / 12);
        }

        Decimal achieve = 0;
        if(tar > 0) {
            achieve = (Decimal.valueOf(qe) / Decimal.valueOf(tar) * 100).setScale(1);
        }

        WidgetReport report = new WidgetReport();
        report.value = achieve;
        report.reportName = 'Enrollment Target Achievement';
        return report;
    }

    @AuraEnabled
    public static WidgetReport getQualifyStay(Id accountId){
        Account thisAccount = AccountSelector.selectAccountById(accountId);
        // List<Reservation__c> reservations = ReservationSelector.selectQualifyReservationByAccountId(accountId);

        WidgetReport report = new WidgetReport();
        Integer totalNights = Integer.valueOf(thisAccount.Number_of_Stays__c);
        // for(Reservation__c eachReservation :reservations){
        //     totalNights = totalNights + Integer.valueOf(eachReservation.NoOfNights__c);
        // }
        report.value = totalNights;
        report.reportName = 'Total Qualified Nights';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getTotalSpend(Id accountId){
        Account thisAccount = AccountSelector.selectAccountById(accountId);

        // List<Reservation__c> reservations = ReservationSelector.selectQualifyReservationByAccountId(accountId);
        Integer totalSpend = Integer.valueOf(thisAccount.Spend_Amount__c);
        // for(Reservation__c eachReservation :reservations){
        //     totalSpend = totalSpend + Integer.valueOf(eachReservation.TotalUSD__c);
        // }
        WidgetReport report = new WidgetReport();
        report.value = totalSpend;
        report.reportName = 'Total Qualified Member Spend (USD)';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getAvailableVoucher(Id accountId){
        List<Voucher> vouchers = LoyaltyMembershipSelector.selectAvailableVoucherByAccountId(accountId);
        
        WidgetReport report = new WidgetReport();
        report.value = vouchers.size();
        report.reportName = 'Total Available Vouchers';
        return report;
    }

    public class WidgetReport{
        @AuraEnabled public Decimal value {get;set;} 
        @AuraEnabled public String  reportName {get;set;}
    }
}
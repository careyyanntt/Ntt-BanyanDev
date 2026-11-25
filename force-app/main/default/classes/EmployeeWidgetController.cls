public without sharing class EmployeeWidgetController {
    @AuraEnabled
    public static WidgetReport getAllGuestArrivalToday(){
        List<Reservation__c> reservations = ReservationSelector.selectReservationToday();

        WidgetReport report = new WidgetReport();
        report.value = reservations.size();
        report.reportName = 'All Guest arrivals today';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getAllMemberArrivalToday(){
        List<Reservation__c> reservations = ReservationSelector.selectMemberReservationToday();

        WidgetReport report = new WidgetReport();
        report.value = reservations.size();
        report.reportName = 'Member arrivals today';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getPropertySignupMTD(){
        User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(thisUser.Hotel_Id__c, System.today().toStartOfMonth());
        Integer total = 0;
        if(!result.isEmpty()) total = Integer.valueOf(result.get(0).get('total'));
        WidgetReport report = new WidgetReport();
        report.value = total;
        report.reportName = 'Property Signups MTD';
        return report;
    }
    @AuraEnabled
    public static WidgetReport getPropertySignupYTD(){
        User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
        Date today = System.today();
        Integer currentYear = today.year();
        Date firstDayOfYear = Date.newInstance(currentYear, 1, 1);
        List<AggregateResult> result = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(thisUser.Hotel_Id__c, firstDayOfYear);
        Integer total = 0;
        if(!result.isEmpty()) total = Integer.valueOf(result.get(0).get('total'));

        WidgetReport report = new WidgetReport();
        report.value = total;
        report.reportName = 'Property Signups YTD';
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
        @AuraEnabled public Integer value {get;set;}
        @AuraEnabled public String  reportName {get;set;}
    }
}
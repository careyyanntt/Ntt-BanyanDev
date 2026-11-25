public with sharing class CustomerReservationRelatedListController {
    @AuraEnabled(cacheable=true)
    public static List<Reservation__c> getReservationByAccountId(Id accountId) {
        return ReservationSelector.selectReservationByAccountId(accountId);
    }
}
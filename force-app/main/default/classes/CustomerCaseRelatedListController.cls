public with sharing class CustomerCaseRelatedListController {
    @AuraEnabled(cacheable=true)
    public static List<Case> getCaseByAccountId(Id accountId) {
        return CaseSelector.selectCaseByAccountId(accountId);
    }
    @AuraEnabled(cacheable=true)
    public static List<Case> getCaseByReservationId(Id reservationId) {
        return CaseSelector.selectCaseByReservationId(reservationId);
    }
}
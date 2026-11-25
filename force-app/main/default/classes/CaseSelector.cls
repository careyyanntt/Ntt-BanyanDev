public with sharing class CaseSelector {
    public interface ICaseSelector {
        List<Case> selectCaseByAccountId(Id accountId);
        List<Case> selectCaseByReservationId(Id reservationId);
        List<Case> selectCaseByIds(Set<Id> caseIds);
    }
    @TestVisible 
    private static ICaseSelector instance; 
    public static ICaseSelector getInstance(){
        if(CaseSelector.instance == null)  setInstance(new CaseSelectorImpl());
        return CaseSelector.instance;
    }
    public static void setInstance(ICaseSelector thisInstance){
        CaseSelector.instance = thisInstance;
    }
    public CaseSelector() {}
    
    public static List<Case> selectCaseByAccountId(Id accountId){
        return getInstance().selectCaseByAccountId(accountId);
    }
    public static List<Case> selectCaseByReservationId(Id reservationId){
        return getInstance().selectCaseByReservationId(reservationId);
    }
    public static List<Case> selectCaseByIds(Set<Id> caseIds){
        return getInstance().selectCaseByIds(caseIds);
    }

    public class CaseSelectorImpl implements ICaseSelector{
        public List<Case> selectCaseByAccountId(Id accountId){
            return [
                SELECT Id, CaseNumber, Subject, Status, Priority, CreatedDate
                FROM Case
                WHERE AccountId = :accountId
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        }
        public List<Case> selectCaseByReservationId(Id reservationId){
            return [
                SELECT Id, CaseNumber, Subject, Status, Priority, CreatedDate
                FROM Case
                WHERE Reservation__c = :reservationId
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        }
        public List<Case> selectCaseByIds(Set<Id> caseIds){
            return [
                SELECT Id, CaseNumber, Status 
                FROM Case 
                WHERE Id in:caseIds
            ];
        }
    }
}
@isTest
public class CaseSelectorTest {
    public virtual class CaseSelectorMock implements CaseSelector.ICaseSelector{
        public virtual List<Case> selectCaseByAccountId(Id accountId){
            return new List<Case>();
        }
        public virtual List<Case> selectCaseByReservationId(Id reservationId){
            return new List<Case>();
        }
        public virtual List<Case> selectCaseByIds(Set<Id> caseIds){
            return new List<Case>();
        }
    }
    @isTest 
    static void selectCaseByAccountId(){
        CaseSelector.selectCaseByAccountId(null);

        CaseSelector.setInstance(new CaseSelectorMock());
        CaseSelector.selectCaseByAccountId(null);
    }
    @isTest 
    static void selectCaseByReservationId(){
        CaseSelector.selectCaseByReservationId(null);

        CaseSelector.setInstance(new CaseSelectorMock());
        CaseSelector.selectCaseByReservationId(null);
    }
    @isTest 
    static void selectCaseByIds(){
        CaseSelector.selectCaseByIds(null);

        CaseSelector.setInstance(new CaseSelectorMock());
        CaseSelector.selectCaseByIds(null);
    }
}
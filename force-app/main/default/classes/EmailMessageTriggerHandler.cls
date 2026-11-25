/**
 * Trigger handler for EmailMessage. Reopens a closed Case when a new email arrives on it.
 *
 * History:
 * 2026-10-15: DigitalAlchemy
 * Reopen status spelled "Reopened" (was "Reopenned", which is not a value in PROD's Case
 * Status list). Case_Restart_SLA_On_Reopen moves the case on to Pending and starts a new SLA.
 *
 */
public class EmailMessageTriggerHandler extends TriggerHandler {
    public List<EmailMessage> newRecords = Trigger.new;
    public List<EmailMessage> oldRecords = Trigger.old;
    public Map<Id,EmailMessage> oldMap = (Map<Id,EmailMessage>)Trigger.oldMap;

    public override void afterInsert(){
        if(TriggerActivation.getInstance().EMAIL_TRIGGER.isReOpenCase) this.doReOpenCase();
    }
    @TestVisible 
    private void doReOpenCase(){
        Set<Id> caseIds = new Set<Id>();
        for(EmailMessage em :newRecords){
            caseIds.add(em.ParentId);
        }

        List<Case> cases = CaseSelector.selectCaseByIds(caseIds);
        List<Case> caseToBeReOpen = new List<Case>();
        for(Case eachCase: cases){
            if(eachCase.Status == 'Closed'){
                // Modified by DigitalAlchemy on 2026/10/15 -- spelling fixed from 'Reopenned' to match the BG status list
                caseToBeReOpen.add(new Case(Id = eachCase.Id, Status = 'Reopened'));
            }
        }
        if(!Test.isRunningTest() && !caseToBeReOpen.isEmpty()) update caseToBeReOpen;
    }
}
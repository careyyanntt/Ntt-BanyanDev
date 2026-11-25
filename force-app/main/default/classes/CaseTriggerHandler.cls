/**
 * Trigger handler for Case: stamps the subject on insert, moves a case taken from a queue to
 * Pending, and attaches the SLA entitlement.
 *
 * History:
 * 2026-10-15: DigitalAlchemy
 * doAddCaseEntitlement only attaches the entitlement to cases created on or after its start
 * date (the SLA go-live date in each org), so cases from before go-live never get an SLA.
 * API version raised from 64.0 to 66.0 (not 67.0: see the pinned-classes register in CLAUDE.md).
 * 2026-11-13: DigitalAlchemy
 * Removed doActivateAssignmentRule, which re-ran the active assignment rule on every new case.
 * Email-to-Case already puts new cases in the Admin HQ queue, and re-assigning them inside the
 * Email-to-Case transaction made Salesforce send "Case transferred to you" to every queue member
 * for every new email. No other process creates cases. A case created by hand now stays with
 * its creator; the "Assign using active assignment rule" checkbox is hidden on both Case
 * layouts so an edit cannot send a case back to the queue by mistake.
 *
 */
public without sharing class CaseTriggerHandler extends TriggerHandler {

    public List<Case> newRecords = Trigger.new;
    public List<Case> oldrecords = Trigger.old;
    public Map<Id,Case> oldMap = (Map<Id,Case>)Trigger.oldMap;

    public override void beforeInsert(){
        this.doStampCaseSubject();
    }
    public override void beforeUpdate(){
        // this.doValidateChangeStatus();
        this.doStampCaseStatus();
        this.doAddCaseEntitlement();
        // this.doChangeCaseOwnerBackForPendingClosed();
    }
    private void doStampCaseSubject(){
        for(Case newCase :this.newRecords){
            if(newCase.Subject == null){
                String property = newCase.PropertyName__c!=null?newCase.PropertyName__c+'-':'';
                newCase.Subject = String.format('{0}{1}-{2}', new List<String>{property, newCase.Type,newCase.GuestName__c});
            }
        }
    }
    private void doStampCaseStatus(){
        for(Case newCase :this.newRecords){
            Case oldCase = oldMap.get(newCase.Id);
            Boolean isNew = newCase.Status == 'New';
            Boolean isChangeOwner = newCase.OwnerId != oldCase.OwnerId; 
            Boolean isOldOwnerQueue = !String.valueOf(oldCase.OwnerId).startsWith('005');
            if(isNew && isChangeOwner && isOldOwnerQueue){
                newCase.Status = 'Pending';
                newCase.AcceptCaseDateTime__c = System.Now();
            }
        }
    }
    private void doAddCaseEntitlement(){
        List<Entitlement> entls = [SELECT StartDate, Id, EndDate, AccountId, AssetId
                                    FROM Entitlement 
                                    WHERE   EndDate >= Today AND
                                            StartDate <= Today AND
                                            Name = 'BanyanEntitlement'        
                                    ];
        if(!entls.isEmpty()){
            Entitlement ent = entls.get(0);
            for(Case newCase :this.newRecords){
                Case oldCase = oldMap.get(newCase.Id);
                Boolean isPending = newCase.Status == 'Pending';
                Boolean isChangeStatus = newCase.Status != oldCase.Status;
                // Modified by DigitalAlchemy on 2026/10/15 -- only cases created on or after the entitlement's
                // start date (the SLA go-live date) get the SLA, so cases from before go-live are left alone
                Boolean isCreatedSinceGoLive = newCase.CreatedDate.date() >= ent.StartDate;

                if(isPending && isChangeStatus && isCreatedSinceGoLive){
                    newCase.EntitlementId = ent.Id;
                }
            }

        }
    }
    // private void doChangeCaseOwnerBackForPendingClosed(){
    //     for(Case newCase :this.newRecords){
    //         Case oldCase = oldMap.get(newCase.Id);
    //         Boolean isPendingClose = newCase.Status == 'Pending Close';
    //         Boolean isChangeStatus = newCase.Status != oldCase.Status; 
    //         if(isPendingClose && isChangeStatus ){
    //             newCase.OwnerId = newCase.CreatedById;
    //         }
    //     }
    // }
    // private void doValidateChangeStatus(){
    //     for(Case newCase :this.newRecords){
    //         Case oldCase = oldMap.get(newCase.Id);
    //         Boolean isClosed = newCase.Status == 'Closed';
    //         Boolean isChangeStatus = newCase.Status != oldCase.Status;
    //         Boolean isCurrentUserCreateCase = UserInfo.getUserId() == newCase.CreatedById; 
    //         if(isClosed && isChangeStatus && !isCurrentUserCreateCase ){
    //             // newCase.addError('You are not allow to closed the case, please contact the creator of the case to close the case.');
    //         }
    //     }
    // }
}
public class AccountTriggerHandler extends TriggerHandler {
    public List<Account> newRecords = Trigger.new;
    public List<Account> oldRecords = Trigger.old;
    public Map<Id,Account> oldMap = (Map<Id,Account>)Trigger.oldMap;

    // DigitalAlchemy 2026-08-13 -- Contact email-quality / Marketing Cloud sync-gate fields
    // (IsOTAAddress__pc, EmailSuppressed__pc, Duplicate_Flag__pc, Sync_To_MC__pc). Lives on
    // AccountTriggerHandler rather than a Contact trigger because ContactTrigger does not fire
    // for Person Account Contacts in this org (confirmed empirically) — AccountTriggerHandler
    // does, and the __pc fields are the same underlying storage as the native Contact fields.
    // The sibling-demotion DML specifically has to run in after-context, not before: Person
    // Account saves can run beforeInsert/beforeUpdate through an internal duplicate-check trial
    // pass that gets discarded before the real save, and a separate Contact DML issued during
    // that trial pass never actually persists even though it reports success at the time
    // (confirmed empirically) — see ContactEmailQualityService.demoteSupersededSiblings.
    public override void beforeInsert(){
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality) ContactEmailQualityService.evaluate(this.newRecords);
    }
    public override void beforeUpdate(){
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality) ContactEmailQualityService.evaluate(this.newRecords);
    }
    public override void afterInsert(){
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality) ContactEmailQualityService.demoteSupersededSiblings(this.newRecords);
    }

    public override void afterUpdate(){
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunEmailQuality)              ContactEmailQualityService.demoteSupersededSiblings(this.newRecords);
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunCreateVoucher)                this.calculateNewVoucherForMember();
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunWithBanyanTierCalculation)    this.calculateNewWithBanyanMembershipTier();
        if(TriggerActivation.getInstance().ACCOUNT_TRIGGER.isRunSyncBackToPMS)                this.syncDatabackToPMS();
    }
    private void calculateNewWithBanyanMembershipTier(){
        List<LoyaltyMembershipService.AccountTierChange> scopeTierChange = new List<LoyaltyMembershipService.AccountTierChange>();
        for(Account newAccount :this.newRecords){
            Account oldAccount = this.oldMap!=null?this.oldMap.get(newAccount.Id):new Account();
            Boolean isChangeTotalStay       = oldAccount.Number_of_Stays__c != newAccount.Number_of_Stays__c;
            Boolean isChangeTotalSpend      = oldAccount.Spend_Amount__c    != newAccount.Spend_Amount__c;
            Boolean isChangeLastYearSpend   = oldAccount.Spend_Amount_Last_Year__c    != newAccount.Spend_Amount_Last_Year__c;
            Boolean isChangeLastYearStay    = oldAccount.Number_of_Stays_Last_Year__c    != newAccount.Number_of_Stays_Last_Year__c;
            Boolean isNewYearEvaluation     = isChangeLastYearSpend || isChangeLastYearStay;
            // add by NTT DATA James Jiang for WeChat Mini Program Integration Project. When member activate Rongxing Card from WeChat Mini Program, recalculate Tier
            Boolean isActivateRongxingCard  = oldAccount.WMPRongxingEndDate__c != newAccount.WMPRongxingEndDate__c;

            if(isChangeTotalStay || isChangeTotalSpend || isChangeLastYearSpend || isChangeLastYearStay || isNewYearEvaluation || isActivateRongxingCard){
                LoyaltyMembershipService.AccountTierChange scopeAccount = new LoyaltyMembershipService.AccountTierChange(newAccount, isNewYearEvaluation, isActivateRongxingCard);
                System.debug('Scope Change Tier :: '+JSON.serialize(scopeAccount));
                scopeTierChange.add(scopeAccount);
            }
        }

        if(!scopeTierChange.isEmpty() ){
            LoyaltyMembershipService.TierCalculation service = new LoyaltyMembershipService.TierCalculation(scopeTierChange);
            if(!System.Test.isRunningTest()) service.execute();
        }
    }
    private void calculateNewVoucherForMember(){
        List<LoyaltyMembershipService.AccountVoucherCreation> scopeCreateVoucher = new List<LoyaltyMembershipService.AccountVoucherCreation>();
        for(Account newAccount :this.newRecords){
            Account oldAccount = this.oldMap!=null?this.oldMap.get(newAccount.Id):new Account();
            Boolean isChangeTotalStay       = oldAccount.Number_of_Stays__c != newAccount.Number_of_Stays__c;
            Boolean isChangeTotalSpend      = oldAccount.Spend_Amount__c    != newAccount.Spend_Amount__c;
            // add by NTT DATA James Jiang for WeChat Mini Program Integration Project. When member activate Rongxing Card from WeChat Mini Program, recalculate Tier
            Boolean isActivateRongxingCard  = oldAccount.WMPRongxingEndDate__c != newAccount.WMPRongxingEndDate__c;

            if(isChangeTotalStay || isChangeTotalSpend || isActivateRongxingCard){
                LoyaltyMembershipService.AccountVoucherCreation scopeAccount = new LoyaltyMembershipService.AccountVoucherCreation(newAccount,oldAccount);
                System.debug('Scope Voucher Creation :: '+JSON.serialize(scopeAccount));
                scopeCreateVoucher.add(scopeAccount);
            }
        }

        if(!scopeCreateVoucher.isEmpty() ){
            LoyaltyMembershipService.VoucherCreation service = new LoyaltyMembershipService.VoucherCreation(scopeCreateVoucher);
            if(!System.Test.isRunningTest()) service.execute();
        }
    }

    /**
     * Only run 1 record at time because enrol is coming from 
     *      - PMS 
     *      - Employee Portal
     *      - Member Portal 
     * which allow only 1 time at transaction
     */
    private void syncDatabackToPMS(){
        // Batch context allows only 1 Queueable per transaction; Visa and other bulk
        // enrollments have no PMS profile to sync to — skip to avoid limit errors.
        if(System.isBatch()) return;
        if(newRecords.size()==1){
            Account thisNewRecord = newRecords.get(0);
            Account thisOldRecord = oldRecords.get(0);
            Boolean isMembership = thisNewRecord.WithBanyanMembershipNumber__c != null;
            Boolean isChangeTier  = thisNewRecord.withBanyanPMSTier__c != thisOldRecord.withBanyanPMSTier__c;
            Boolean isChangeEmail = thisNewRecord.PersonEmail != thisOldRecord.PersonEmail; 
            Boolean isChangePhone = thisNewRecord.PersonMobilePhone != thisOldRecord.PersonMobilePhone; 
            Boolean isChangeMembership = thisNewRecord.WithBanyanMembershipNumber__c != thisOldRecord.WithBanyanMembershipNumber__c && thisNewRecord.WithBanyanMembershipNumber__c != null;


            if(isMembership && (isChangeEmail || isChangePhone || isChangeMembership || isChangeTier) ){
                if(!System.Test.isRunningTest()) PMSCallout.updateGuestMembership(thisOldRecord, thisNewRecord);
            }
        }
    }
}
public class TriggerActivation {
    public static TriggerActivation instance;
    public static TriggerActivation getInstance(){
        if(instance == null) instance = new TriggerActivation();
        return instance;
    }
    public static void setInstance(TriggerActivation mock){
        instance = mock;
    }

    public Boolean isRunTrigger = true;
    public AccountTrigger           ACCOUNT_TRIGGER;
    public ReservationTrigger       RESERVATION_TRIGGER;
    public LoyaltyMemberTierTrigger MEMBERTIER_TRIGGER;
    public VoucherTrigger           VOUCHER_TRIGGER;
    public MemberTrigger            MEMBER_TRIGGER;
    public EmailMessageTrigger      EMAIL_TRIGGER;
    public TriggerActivation(){
        TriggerActivation__c config = TriggerActivation__c.getInstance();
        this.isRunTrigger           = config.isRunTrigger__c;
        this.ACCOUNT_TRIGGER        = new AccountTrigger(config);
        this.RESERVATION_TRIGGER    = new ReservationTrigger(config);
        this.MEMBERTIER_TRIGGER     = new LoyaltyMemberTierTrigger(config);
        this.VOUCHER_TRIGGER        = new VoucherTrigger(config);
        this.MEMBER_TRIGGER         = new MemberTrigger(config);
        this.EMAIL_TRIGGER          = new EmailMessageTrigger(config);
    }



    // sub class 
    public class AccountTrigger{
        public Boolean isRun                            = true;
        public Boolean isRunWithBanyanTierCalculation   = true;
        public Boolean isRunSyncBackToPMS               = true;
        public Boolean isRunCreateVoucher               = true;
        public Boolean isRunEmailQuality                = true;
        public AccountTrigger(TriggerActivation__c config){
            this.isRun = config.AccountTrigger__c;
            this.isRunWithBanyanTierCalculation = config.AccountTrigger_isRunWithBanyanTierCal__c;
            this.isRunSyncBackToPMS = config.AccountTrigger_isRunSyncBackToPMS__c;
            this.isRunCreateVoucher = config.AccountTrigger_isRunCreateVoucher__c;
            this.isRunEmailQuality = config.AccountTrigger_isRunEmailQuality__c;
        }
        public AccountTrigger(){}
    }
    public class ReservationTrigger{
        public Boolean isRun                            = true;
        public Boolean isRunValidateStatus              = true;
        public Boolean isRunStampPostSurveyURL          = true;
        public Boolean isRunCreateTransactionJournal    = true; 
        public ReservationTrigger(TriggerActivation__c config){
            this.isRun                      = config.ReservationTrigger__c; 
            this.isRunValidateStatus        = config.ReservationTrigger_isRunValidateStatus__c;
            this.isRunStampPostSurveyURL    = config.ReservationTrigger_isRunStampPostSurvey__c;
            this.isRunCreateTransactionJournal = config.ReservationTrigger_isRunCreateTJ__c;
        }
        public ReservationTrigger(){}
    }
    public class LoyaltyMemberTierTrigger{
        public Boolean isRun                            = true; 
        public Boolean isStampContactId                 = true; 
        public Boolean isStampPreviousTierAPI           = true; 
        public Boolean isStampExpectedTierExpiration    = true;
        public LoyaltyMemberTierTrigger(TriggerActivation__c config){
            this.isRun                          = config.MemberTierTrigger__c;
            this.isStampContactId               = config.MemberTierTrigger_isStampContactId__c;
            this.isStampPreviousTierAPI         = config.MemberTierTrigger_isStampPreviousTier__c;
            this.isStampExpectedTierExpiration  = config.MemberTierTrigger_doExpectedTierExpire__c;
        }
        public LoyaltyMemberTierTrigger(){}

    }
    public class VoucherTrigger{
        public Boolean isRun = true; 
        public Boolean isGenerateVoucherCode = true; 
        public Boolean isNotifyToWMP = true; 
        public Boolean isNotifyToCBS = true; //Add by Nttdata for CBS integration on 2026/10/19
        public VoucherTrigger(TriggerActivation__c config){
            this.isRun                  = config.VoucherTrigger__c; 
            this.isGenerateVoucherCode  = config.VoucherTrigger_isGenerateCode__c;
            this.isNotifyToWMP  = config.VoucherTrigger_isNotifyToWMP__c;
            this.isNotifyToCBS  = config.VoucherTrigger_isNotifyToCBS__c;
        }
        public VoucherTrigger(){}
    }
    public class MemberTrigger{
        public Boolean isRun = true; 
        public Boolean isCancelVoucher = true; 
        public MemberTrigger(TriggerActivation__c config){
            this.isRun = config.MemberTrigger__c; 
            this.isCancelVoucher = config.MemberTrigger_isCancelVoucher__c;
        }
        public MemberTrigger(){}
    }
    public class EmailMessageTrigger{
        public Boolean isRun = true;
        public Boolean isReOpenCase = true;
        public EmailMessageTrigger(TriggerActivation__c config){
            this.isRun = config.EmailMessageTrigger__c;
            this.isReOpenCase = config.EmailMessageTrigger_isReOpenCase__c;
        }
    }
}
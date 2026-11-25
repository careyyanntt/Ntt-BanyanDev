//Added by Nttdata on 2026/05/12
//Added event after updated voucher by Nttdata on 2026/10/22
trigger VoucherTrigger on Voucher (before insert, before update, after insert, after update) {
    if(TriggerActivation.getInstance().isRunTrigger && TriggerActivation.getInstance().VOUCHER_TRIGGER.isRun){
        new VoucherTriggerHandler().run();
    }
}
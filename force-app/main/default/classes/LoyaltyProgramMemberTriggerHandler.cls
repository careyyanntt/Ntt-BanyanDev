/**
 * Trigger handler for LoyaltyProgramMember (before update, guarded by the
 * TriggerActivation MEMBER_TRIGGER kill switch in LoyaltyProgramMemberTrigger).
 * Reacts to MemberStatus transitions: voucher issuance on activation, voucher
 * cancellation on member cancellation, and the member-activation stamp that
 * anchors the Visa partner benefit expiries.
 *
 * This handler can be called by:
 * - LoyaltyProgramMemberTrigger (before update)
 *
 * Key Features:
 * - doCreateVoucher: reservation-based voucher issuance when a member activates
 * - doCancelVoucher: cancels open vouchers when a member is cancelled (kill-switched)
 * - doStampMemberActivation: stamps MemberActivationDate__c once and re-anchors
 *   the Visa tag / fast-track expiries to the activation date (BG spec 2026-07-14)
 *
 * @group Loyalty
 * @see LoyaltyProgramMemberTrigger
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-07-15: DigitalAlchemy
 * Added file header. Added doStampMemberActivation (BG Visa tier-calculation spec,
 * 2026-07-14): stamps MemberActivationDate__c the first time MemberStatus becomes
 * Active; for Visa-tagged members extends TagExpiryDate__c to activation + 1 year
 * (tagging-date fallback until then) and re-stamps FastTrackExpiryDate__c to
 * MAX(activation + 6 months, 31 Aug 2027 floor) while the fast track is eligible.
 *
 */
public class LoyaltyProgramMemberTriggerHandler extends TriggerHandler {
    public List<LoyaltyProgramMember> newRecords = Trigger.new;
    public List<LoyaltyProgramMember> oldRecords = Trigger.old;
    public Map<Id,LoyaltyProgramMember> oldMap = (Map<Id,LoyaltyProgramMember>)Trigger.oldMap;

    public override void beforeUpdate(){
        this.doStampMemberActivation();
        if(TriggerActivation.getInstance().MEMBER_TRIGGER.isCancelVoucher) this.doCancelVoucher();
        this.doCreateVoucher();
    }

    // Stamps MemberActivationDate__c the first time a member transitions to Active and
    // re-anchors the Visa partner benefit expiries to the activation date per the BG
    // Visa tier-calculation spec (2026-07-14):
    // - TagExpiryDate__c      -> activation + 1 year (extends the tagging-date fallback
    //   stamped by VisaCardholderBatch; members who never activate expire on the fallback)
    // - FastTrackExpiryDate__c -> MAX(activation + 6 months, 31 Aug 2027 floor)
    // Before-save context: field writes only, no DML. Members created directly as Active
    // (e.g. Member Portal self-reg) never pass through this update transition — their
    // Visa expiries keep the batch-stamped values, which is the intended fallback.
    @TestVisible
    private void doStampMemberActivation(){
        for(LoyaltyProgramMember member :this.newRecords){
            LoyaltyProgramMember oldRecord = oldMap.get(member.Id);
            Boolean isChangeStatus  = member.MemberStatus != oldRecord.MemberStatus;
            Boolean isStatusActive  = member.MemberStatus == 'Active';
            Boolean isNotYetStamped = member.MemberActivationDate__c == null;
            if(!(isChangeStatus && isStatusActive && isNotYetStamped)) continue;

            Date activationDate = Date.today();
            member.MemberActivationDate__c = activationDate;

            // TAG_VIPB ('Visa Infinite') is a substring of TAG_VIPA ('Visa Infinite
            // Private & Privilege'), so one contains() covers both cardholder tiers —
            // same detection trick as the LPM after-save orchestrator flow.
            Boolean hasVisaTag = member.Tag__c != null
                && member.Tag__c.contains(VisaBatchUploadConstants.TAG_VIPB);
            if(hasVisaTag){
                member.TagExpiryDate__c = activationDate.addYears(VisaBatchUploadConstants.TAG_VALIDITY_YEARS);
            }
            if(member.FastTrackEligible__c == true){
                Date windowEnd = activationDate.addMonths(VisaBatchUploadConstants.FAST_TRACK_WINDOW_MONTHS);
                member.FastTrackExpiryDate__c = windowEnd > VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE
                    ? windowEnd
                    : VisaBatchUploadConstants.FAST_TRACK_FLOOR_DATE;
            }
        }
    }
    @TestVisible 
    private void doCreateVoucher(){
        List<LoyaltyProgramMember> scopeCreateVoucher = new List<LoyaltyProgramMember>();
        for(LoyaltyProgramMember member :this.newRecords){
            LoyaltyProgramMember oldRecord = oldMap.get(member.Id);
            Boolean isChangeStatus = member.MemberStatus != oldRecord.MemberStatus; 
            Boolean isStatusActive = member.MemberStatus == 'Active';
            if(isChangeStatus && isStatusActive){
                scopeCreateVoucher.add(member);
            }
        }
        LoyaltyMembershipService.VoucherCreationByReservation handler = new LoyaltyMembershipService.VoucherCreationByReservation(scopeCreateVoucher);
        handler.execute();

    }
    @TestVisible
    private void doCancelVoucher(){
        // check if member is change status to cancel 
        Set<Id> memberScopeIds = new Set<Id>();
        for(LoyaltyProgramMember lpm :this.newRecords){
            LoyaltyProgramMember oldRecord = oldMap.get(lpm.Id);
            Boolean isChangeStatus = lpm.MemberStatus != oldRecord.MemberStatus;
            Boolean isStatusCancel = lpm.MemberStatus == 'Cancelled';
            if(isChangeStatus && isStatusCancel) memberScopeIds.add(lpm.Id);
        }
        List<Voucher> voucherToBeCancel = VoucherSelector.selectVoucherByMemberIds(memberScopeIds);
        for(Voucher vouc :voucherToBeCancel){
            vouc.Status = 'Cancelled';
            vouc.CancellationReason__c = 'Member cancelled';
        }
        if(!Test.isRunningTest() && !voucherToBeCancel.isEmpty() ) update voucherToBeCancel;

    }
}
/**
 * Trigger handler for the LoyaltyMemberTier object.
 * Maintains Contact__c stamp, previous tier audit fields, and PMS tier on the parent Account.
 *
 * This service can be called by:
 * - LoyaltyMemberTierTrigger (before/after insert and update)
 *
 * Key Features:
 * - stampContactId: denormalises ContactId onto the tier record
 * - stampPreviousTierAPI: captures the old tier API name on tier change
 * - stampExpectedTierExpiration: computes tier + 1 year expiry
 * - stampPMSTier: syncs PMS tier on the Account and clears FastTrack fields on upgrade
 * - issueVisaStatusMatchTierVouchers: issues the accumulative tier vouchers when a tier
 *   change was granted by the VISA Tier Processing status match (organic upgrades get
 *   theirs from the AccountTriggerHandler stay/spend path instead)
 *
 * @group Loyalty
 *
 * History:
 * 2026-06-23: DigitalAlchemy
 * stampPMSTier now clears FastTrackEligible__c and FastTrackExpiryDate__c on LoyaltyProgramMember
 * when a tier change is detected for an eligible member, preventing stale fast-track benefits post-upgrade.
 *
 * 2026-07-10: DigitalAlchemy
 * Added issueVisaStatusMatchTierVouchers (BG demo feedback): a VISA VIP A member status-matched
 * to Tier 3 receives the same MemberAccumulative tier vouchers as an organic upgrade, for every
 * tier crossed, via LoyaltyMembershipService.VoucherCreation.executeForTierGrants. Tier
 * MemberBenefits already flow from the Assign_Member_Tier_Benefits flow on any tier save.
 *
 * 2026-07-13: DigitalAlchemy
 * Added stampVisaStatusMatchTierExpiration (BG demo feedback): a status-matched tier now
 * expires on the last day of NEXT year from enrollment (overriding the tier group's
 * Anniversary grant+1yr default written by the LPP). The new-year evaluation guard in
 * LoyaltyMembershipService keeps skipping the member while this date is unexpired.
 *
 */
public class LoyaltyMemberTierTriggerHandler extends TriggerHandler {
    public List<LoyaltyMemberTier> newRecords = Trigger.new;
    public List<LoyaltyMemberTier> oldRecords = Trigger.old;
    public Map<Id,LoyaltyMemberTier> oldMap = (Map<Id,LoyaltyMemberTier>)Trigger.oldMap;

    public override void beforeInsert(){
        this.stampContactId();
        this.stampVisaStatusMatchTierExpiration();
    }
    public override void beforeUpdate(){
        this.stampContactId();
        this.stampPreviousTierAPI();
        // Runs before stampExpectedTierExpiration so the expected date derives from the corrected expiration.
        this.stampVisaStatusMatchTierExpiration();
        this.stampExpectedTierExpiration();
    }
    public override void afterInsert(){
        this.stampPMSTier();
        this.issueVisaStatusMatchTierVouchers();
    }
    public override void afterUpdate(){
        this.stampPMSTier();
        this.issueVisaStatusMatchTierVouchers();
    }
    @TestVisible
    private void stampContactId(){
        Set<Id> memberIds = new Set<Id>();
        for(LoyaltyMemberTier memberTier :newRecords){
            memberIds.add(memberTier.LoyaltyMemberId);
        }
        List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByIds(memberIds);
        Map<Id, LoyaltyProgramMember> memberById = new Map<Id, LoyaltyProgramMember>();
        for(LoyaltyProgramMember eachMember:members){
            memberById.put(eachMember.Id, eachMember);
        }
        for(LoyaltyMemberTier memberTier :newRecords){
            memberTier.Contact__c = memberById.containsKey(memberTier.LoyaltyMemberId)?memberById.get(memberTier.LoyaltyMemberId).ContactId:null;
        }

    }
    @TestVisible
    private void stampPreviousTierAPI(){
        Set<Id> tierIds = new Set<Id>();
        for(LoyaltyMemberTier memberTier :newRecords){
            LoyaltyMemberTier oldRecord = oldMap.get(memberTier.Id);
            tierIds.add(oldRecord.LoyaltyTierId);
            tierIds.add(memberTier.LoyaltyTierId);
        }
        Map<Id, LoyaltyTier> tierById = new Map<Id, LoyaltyTier>();
        List<LoyaltyTier> tiers = LoyaltyMembershipSelector.selectLoyaltyTierByIds(tierIds);
        System.debug('tier by id '+tierById);
        for(LoyaltyTier eachTier:tiers){
            tierById.put(eachTier.Id, eachTier);
        }
        for(LoyaltyMemberTier memberTier :newRecords){
            LoyaltyMemberTier oldRecord = oldMap.get(memberTier.Id);
            Boolean isChangeTier = oldRecord.LoyaltyTierId != memberTier.LoyaltyTierId;
            memberTier.PreviousTierAPIName__c = (isChangeTier && tierById.containsKey(oldRecord.LoyaltyTierId))?tierById.get(oldRecord.LoyaltyTierId).APIName__c:memberTier.PreviousTierAPIName__c;
        }
    }
    @TestVisible
    private void stampExpectedTierExpiration(){
        for(LoyaltyMemberTier memberTier :this.newRecords){
            if(memberTier.ExpectedTierExpirationDate__c == null){
                memberTier.ExpectedTierExpirationDate__c = memberTier.TierExpirationDate!=null?memberTier.TierExpirationDate.addYears(1):null;
            }
        }
    }

    // Per BG demo feedback (2026-07-13): a VISA status-matched tier expires on the LAST DAY
    // OF NEXT YEAR from the day of enrollment (e.g. granted 2026-07-13 → 2027-12-31).
    // The LPP ChangeMemberTier action writes the tier group's Anniversary default
    // (grant + 1 year), so the date is corrected here in the before-save of the write that
    // carries the status-match reason. Gated on the tier or reason actually changing so a
    // later unrelated update (e.g. the annual evaluation re-dating an EXPIRED status-match
    // tier back to standard year-end) is never overridden.
    @TestVisible
    private void stampVisaStatusMatchTierExpiration(){
        Date lastDayOfNextYear = Date.newInstance(System.today().year() + 2, 1, 1).addDays(-1);
        for(LoyaltyMemberTier memberTier :this.newRecords){
            LoyaltyMemberTier oldRecord = oldMap != null ? oldMap.get(memberTier.Id) : null;
            Boolean isStatusMatch = memberTier.ReasonForChange != null
                && memberTier.ReasonForChange.contains(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH);
            Boolean isStatusMatchWrite = oldRecord == null
                || oldRecord.LoyaltyTierId != memberTier.LoyaltyTierId
                || oldRecord.ReasonForChange != memberTier.ReasonForChange;
            if(isStatusMatch && isStatusMatchWrite){
                memberTier.TierExpirationDate = lastDayOfNextYear;
            }
        }
    }

    @TestVisible
    private void stampPMSTier(){
        Map<Id, Account> accountToUpdate = new Map<Id, Account>();
        Map<Id, LoyaltyProgramMember> membersToUpdate = new Map<Id, LoyaltyProgramMember>();
        Set<Id> memberIds = new Set<Id>();
        for(LoyaltyMemberTier memberTier :newRecords){
            memberIds.add(memberTier.LoyaltyMemberId);
        }
        List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByIds(memberIds);
        Map<Id, LoyaltyProgramMember> memberById = new Map<Id, LoyaltyProgramMember>();
        for(LoyaltyProgramMember eachMember:members){
            memberById.put(eachMember.Id, eachMember);
        }

        Set<Id> tierIds = new Set<Id>();
        for(LoyaltyMemberTier memberTier :newRecords){
            tierIds.add(memberTier.LoyaltyTierId);
        }
        Map<Id, LoyaltyTier> tierById = new Map<Id, LoyaltyTier>();
        List<LoyaltyTier> tiers = LoyaltyMembershipSelector.selectLoyaltyTierByIds(tierIds);
        for(LoyaltyTier eachTier:tiers){
            tierById.put(eachTier.Id, eachTier);
        }
        for(LoyaltyMemberTier memberTier :newRecords){
            LoyaltyMemberTier oldRecord = oldMap!=null?oldMap.get(memberTier.Id):null;
            Boolean isChangeTier = oldRecord==null || oldRecord.LoyaltyTierId != memberTier.LoyaltyTierId;

            if(isChangeTier && tierById.containsKey(memberTier.LoyaltyTierId)){
                Id accountId =  memberById.containsKey(memberTier.LoyaltyMemberId)?memberById.get(memberTier.LoyaltyMemberId).Contact.AccountId:null;
                accountToUpdate.put(accountId, new Account(Id = accountId, withBanyanPMSTier__c = tierById.get(memberTier.LoyaltyTierId).PMSMemberType__c ));

                LoyaltyProgramMember lpm = memberById.get(memberTier.LoyaltyMemberId);
                if (lpm != null && lpm.FastTrackEligible__c) {
                    membersToUpdate.put(memberTier.LoyaltyMemberId, new LoyaltyProgramMember(
                        Id                     = memberTier.LoyaltyMemberId,
                        FastTrackEligible__c   = false,
                        FastTrackExpiryDate__c = null
                    ));
                }
            }
        }
        if(!Test.isRunningTest() && !accountToUpdate.isEmpty()) update accountToUpdate.values();
        if(!Test.isRunningTest() && !membersToUpdate.isEmpty()) update membersToUpdate.values();
    }

    // Issues the MemberAccumulative tier vouchers for tier changes granted by the
    // VISA Tier Processing status match (ReasonForChange contains the LPP marker) —
    // per BG demo feedback (2026-07-10) a status-matched member receives the same
    // vouchers as an organic upgrade, for every tier crossed. Organic upgrades are
    // NOT handled here: their vouchers come from AccountTriggerHandler's stay/spend
    // path, and this method's ReasonForChange gate keeps the two paths disjoint.
    @TestVisible
    private void issueVisaStatusMatchTierVouchers(){
        // Cheap pre-filter first — no SOQL unless a status-match tier change is present.
        List<LoyaltyMemberTier> statusMatchedTiers = new List<LoyaltyMemberTier>();
        for(LoyaltyMemberTier memberTier :newRecords){
            LoyaltyMemberTier oldRecord = oldMap!=null?oldMap.get(memberTier.Id):null;
            Boolean isChangeTier = oldRecord==null || oldRecord.LoyaltyTierId != memberTier.LoyaltyTierId;
            Boolean isStatusMatch = memberTier.ReasonForChange != null
                && memberTier.ReasonForChange.contains(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH);
            if(isChangeTier && isStatusMatch){
                statusMatchedTiers.add(memberTier);
            }
        }
        if(statusMatchedTiers.isEmpty()) return;

        // Sequence lookup over the full withBanyan tier master — needed to expand
        // "old tier → new tier" into every tier crossed by the status match.
        Map<Id, LoyaltyTier> masterTierById = new Map<Id, LoyaltyTier>();
        List<LoyaltyTier> masterTiers = LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();
        for(LoyaltyTier eachTier :masterTiers){
            masterTierById.put(eachTier.Id, eachTier);
        }

        Set<Id> memberIds = new Set<Id>();
        for(LoyaltyMemberTier memberTier :statusMatchedTiers){
            memberIds.add(memberTier.LoyaltyMemberId);
        }
        Map<Id, Id> contactIdByMemberId = new Map<Id, Id>();
        for(LoyaltyProgramMember eachMember :LoyaltyMembershipSelector.selectLoyaltyProgramMemberByIds(memberIds)){
            contactIdByMemberId.put(eachMember.Id, eachMember.ContactId);
        }

        Map<Id, Set<Id>> tierIdsByMemberId = new Map<Id, Set<Id>>();
        for(LoyaltyMemberTier memberTier :statusMatchedTiers){
            LoyaltyTier newTier = masterTierById.get(memberTier.LoyaltyTierId);
            if(newTier == null) continue;
            LoyaltyMemberTier oldRecord = oldMap!=null?oldMap.get(memberTier.Id):null;
            // Old sequence defaults to 1 (base tier) when the prior tier is unknown —
            // a fresh status-matched member starts from the enrollment base tier.
            Integer oldSequence = (oldRecord != null && masterTierById.containsKey(oldRecord.LoyaltyTierId))
                ? masterTierById.get(oldRecord.LoyaltyTierId).SequenceNumber
                : 1;
            // Every tier crossed gets its vouchers — same outcome as stepping through
            // the tiers organically without the Tier 1/2 stay qualifiers.
            Set<Id> crossedTierIds = new Set<Id>();
            for(LoyaltyTier eachTier :masterTiers){
                if(eachTier.SequenceNumber > oldSequence && eachTier.SequenceNumber <= newTier.SequenceNumber){
                    crossedTierIds.add(eachTier.Id);
                }
            }
            if(!crossedTierIds.isEmpty()){
                tierIdsByMemberId.put(memberTier.LoyaltyMemberId, crossedTierIds);
            }
        }

        new LoyaltyMembershipService.VoucherCreation().executeForTierGrants(tierIdsByMemberId, contactIdByMemberId);
    }
}
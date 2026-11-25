/**
 * Core loyalty membership service: member construction, tier calculation,
 * and voucher creation for the withBanyan programme.
 *
 * This service can be called by:
 * - AccountTriggerHandler (tier calculation and voucher creation on stay/spend change)
 * - EnrollmentUtils (member construction)
 *
 * Key Features:
 * - TierCalculation: real-time upgrade, annual new-year re-evaluation, Rongxing Card
 *   handling (NTT WeChat MP), VIPB fast-track threshold, VISA VIP A status-match guard
 * - VoucherCreation: tier-benefit voucher issuance on stay/spend/tier change
 *
 * @group Loyalty
 * @see AccountTriggerHandler
 * @see LoyaltyMembershipSelector
 *
 * History:
 * 2026-05-28: NTT DATA
 * Revised tier logic for the WeChat Mini Program integration (Rongxing Card scenarios).
 *
 * 2026-07-07: DigitalAlchemy
 * calculateNextTier: (1) ported the VIPB fast-track override — while a member's fast track
 * is active (FastTrackEligible__c + unexpired FastTrackExpiryDate__c), the immediate next
 * tier's LoyaltyTier.FastTrackThreshold__c replaces MinimumStay__c (real-time path only);
 * (2) added the VISA VIP A status-match guard — the annual new-year evaluation skips members
 * whose current tier was granted by the VISA Tier Processing LPP and is still within its
 * TierExpirationDate, so the +1-year status-match tier is not wiped or re-dated.
 * ReasonForChange magic string moved to LoyaltyMemberTierConstants.
 *
 * 2026-07-15: DigitalAlchemy
 * calculateNextTier: null-safe spend check in the fast-track reason detection — a null
 * Account.Spend_Amount__c degraded REASON_VIPB_FAST_TRACK to the generic reason because
 * `null < MinimumSpend__c` is false in Apex. Surfaced by the import-time VIPB Tier-2
 * evaluation (VisaCardholderBatch) on accounts with no processed spend.
 *
 * 2026-07-13: DigitalAlchemy
 * calculateNextTier: a real-time upgrade the member only reached through the VIPB
 * fast-track threshold now stamps ReasonForChange = 'Visa Infinite - Fast Track'
 * (LoyaltyMemberTierConstants.REASON_VIPB_FAST_TRACK) per BG demo feedback; upgrades
 * that also meet the standard minimums keep 'Based on Past Activities or Tier.'.
 *
 * 2026-07-10: DigitalAlchemy
 * VoucherCreation: extracted addVouchersForTier out of doCalculateVoucher (no behaviour
 * change) and added executeForTierGrants — reuses the same tier-benefit query, voucher-
 * definition query, voucher construction and DML for tier grants already determined by
 * the caller. Used by LoyaltyMemberTierTriggerHandler for VISA Tier-3 status-match
 * upgrades (BG demo feedback: status-matched members receive the same tier vouchers as
 * an organic upgrade; doCalculateVoucher's stay/spend requalification cannot serve them).
 *
 * 2026-07-16: DigitalAlchemy
 * Instant-perk once-only guard (Weber, after the PROD double-issuance on WMP go-live):
 * VoucherCreationByReservation now flags Instant_Perk_Vouchers_Issued__c = true on every
 * reservation it issues for (doDML), and its scope query already excludes flagged
 * reservations (ReservationSelector). Pairs with the same guard in
 * ReservationService.doCreateVoucher — one instant-perk set per reservation, whichever
 * path (check-in event or member activation) legitimately fires first.
 *
 * 2026-07-20: DigitalAlchemy
 * constructLoyaltyProgramMember: replaced the unlocked LoyaltyMembershipSelector.
 * getLatestMembershipNumber() read with SequenceNumberSelector.reserveNextBlock — closes
 * the duplicate-MembershipNumber race documented in docs/rca/pms-enrollment-duplicate-lpm-rca.md
 * (permanent fix, paired with the same treatment for Voucher.VoucherCode). Also stamps the
 * new MembershipNumberUnique__c backstop field.
 *
 */
public class LoyaltyMembershipService {
    // Permanent fix (2026-07-20, DigitalAlchemy): membership-number generation now goes
    // through SequenceNumberSelector.reserveNextBlock, which locks a per-year-prefix
    // SequenceNumber__c row with FOR UPDATE before incrementing — closing the unlocked
    // SELECT ... ORDER BY MembershipNumber DESC LIMIT 1 race in the retired
    // LoyaltyMembershipSelector.getLatestMembershipNumber() (docs/rca/pms-enrollment-duplicate-lpm-rca.md
    // Section 4.1/7.2). MembershipNumberUnique__c is stamped alongside the standard
    // MembershipNumber field as the database-level uniqueness backstop the RCA flagged
    // as missing — MembershipNumber itself is a standard field and cannot be made Unique.
    public static LoyaltyProgramMember constructLoyaltyProgramMember(Id loyaltyProgramId,Id contactId){
        String prefix = 'WB'+String.valueOf(System.Today().year()).substring(2);
        Integer currentNumber = SequenceNumberSelector.reserveNextBlock(SequenceNumberConstants.memberKey(prefix), 1);
        String memberNumber = prefix + StringUtil.leftPadZeros(String.valueOf(currentNumber), 7);
        Date endOfThisYear = Date.newInstance(System.today().year()+1, 1,1).addDays(-1);

        return new LoyaltyProgramMember(
            ProgramId = loyaltyProgramId,
            ContactId = contactId,
            EnrollmentDate = System.Today(),
            MemberStatus = 'Pending Activation',
            MembershipNumber = memberNumber,
            MembershipNumberUnique__c = memberNumber,
            RegisterDate__c = System.Today()

        );
    }

    public virtual class TierCalculation{
        // scope
        private List<AccountTierChange> newAccount;

        // master data 
        private List<LoyaltyTier> masterTiers;
        // tier change 
        private List<LoyaltyManagement.ChangeTierInput> memberTiersToChange;
        private List<LoyaltyManagement.ChangeTierOutput> results;
        @TestVisible private List<LoyaltyMemberTier> memberTiersToUpdate;

        public TierCalculation(List<AccountTierChange> scopeAccount){
            this.newAccount = scopeAccount;
            this.memberTiersToChange = new List<LoyaltyManagement.ChangeTierInput>();
            this.memberTiersToUpdate = new List<LoyaltyMemberTier>();
        }
        public void execute(){
            this.queryData();
            this.calculateNextTier();
            this.doDML();
        }
        private void queryData(){
            this.queryMasterTier();
            this.queryExistLoyaltyProgramMember();
        }
        private void queryMasterTier(){
            this.masterTiers = LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();
        }
        
        private void queryExistLoyaltyProgramMember(){
            // with tier 
            Set<Id> contactIds = new Set<Id>();
            for(AccountTierChange scope :newAccount){
                if(scope.record.PersonContactId!=null) contactIds.add(scope.record.PersonContactId);
            }
            List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>();
            if(!contactIds.isEmpty()) members = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByContactIds(contactIds);
            Map<Id, LoyaltyProgramMember> memberByContactId = new Map<Id,LoyaltyProgramMember>();
            for(LoyaltyProgramMember member :members){
                memberByContactId.put(member.ContactId, member);
            }
            for(AccountTierChange scope :newAccount){
                if(scope.record.PersonContactId!=null) scope.member = memberByContactId.get(scope.record.PersonContactId);
            }
        }
        // 2026.05.28, NTT DATA revise the logic for WeChat Mini Program Integration project
        private void calculateNextTier(){
            Date lastDayOfYear = Date.newInstance(System.today().year()+1, 1,1).addDays(-1);
            for(AccountTierChange scope :newAccount){
                if(scope.member == null){
                    continue;
                }
                LoyaltyTier currentTierData = scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier;
                Decimal totalStay   = scope.isNewYearEvaluation?scope.record.Number_of_Stays_Last_Year__c:scope.record.Number_of_Stays__c;
                Decimal totalSpend  = scope.isNewYearEvaluation?scope.record.Spend_Amount_Last_Year__c:scope.record.Spend_Amount__c;
                Integer currentTier = scope.isNewYearEvaluation?0:scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier.SequenceNumber;

                LoyaltyTier nextTier;
                System.debug('data 1'+JSON.serialize(new Map<String,Object>{
                    'totalStay' => totalStay,
                    'totalSpend' => totalSpend,
                    'currentTier' => currentTier,
                    'this.masterTiers' => this.masterTiers
                }));
                // Modified by DigitalAlchemy on 2026/07/07 -- VIPB fast-track: while active, the
                // immediate next tier's FastTrackThreshold__c replaces MinimumStay__c (real-time only)
                Boolean isFastTrackActive = !scope.isNewYearEvaluation
                    && scope.member.FastTrackEligible__c == true
                    && scope.member.FastTrackExpiryDate__c != null
                    && scope.member.FastTrackExpiryDate__c >= System.today();
                LoyaltyTier tier2 = null;
                LoyaltyTier updateTier = null;
                Date expireDate = null;
                String reasonForChange = LoyaltyMemberTierConstants.REASON_PAST_ACTIVITIES;
                for(LoyaltyTier eachTier :this.masterTiers){
                    // Fast track lowers the stay threshold for the immediate next tier only,
                    // so the discount moves the member exactly one step (no tier skipping)
                    Boolean isImmediateNextTier         = eachTier.SequenceNumber == currentTier + 1;
                    Decimal effectiveMinStay            = (isFastTrackActive && isImmediateNextTier && eachTier.FastTrackThreshold__c != null)
                                                            ? eachTier.FastTrackThreshold__c
                                                            : eachTier.MinimumStay__c;
                    Boolean isEligibleForStay           = totalStay >= effectiveMinStay;
                    Boolean isEligibleForSpend          = totalSpend >= eachTier.MinimumSpend__c;
                    Boolean isCurrentTierUnderThisTier  = currentTier < eachTier.SequenceNumber;

                    if( (isEligibleForSpend || isEligibleForStay) && isCurrentTierUnderThisTier ){
                        nextTier = eachTier;
                    }

                    if (tier2 == null && eachTier.SequenceNumber == 2) {
                        tier2 = eachTier;
                    }
                }
                System.debug('data 2'+JSON.serialize(new Map<String,Object>{
                    'nextTier' => nextTier
                }));
                if (tier2 == null) {
                    continue;
                }
                // scenario: activate Rongxing Card
                if (scope.isActivateRongxingCard) {
                    System.debug('processing rongxing card activation');
                    // upgrade to T2 if not already, and set TierExpirationDate to the end of NEXT year
                    // no effect to T3/T4
                    Date rongxingEndDate = scope.member.Contact.Account.WMPRongxingEndDate__c;
                    if (rongxingEndDate != null) {
                        Date rongxingActivateDate = Date.newInstance(rongxingEndDate.year() - 1, rongxingEndDate.month(), rongxingEndDate.day()).addDays(1);
                        Date lastDayOfNextYear = Date.newInstance(rongxingActivateDate.year() + 2, 1, 1).addDays(-1);

                        // upgrade T1 => T2
                        if (currentTierData.SequenceNumber == 1) {
                            System.debug('rongxing card activation, upgrade to Tier 2');
                            updateTier = tier2;
                            expireDate = lastDayOfNextYear;
                        }
                        // set T2 expiration date
                        else if (currentTierData.SequenceNumber == 2) {
                            System.debug('rongxing card activation, extend expiration date');
                            updateTier = currentTierData;
                            expireDate = lastDayOfNextYear;
                        }
                    }
                }
                // scenario: new year batch re-cauculate tier
                else if (scope.isNewYearEvaluation) {
                    System.debug('processing new year evaluation');
                    // Modified by DigitalAlchemy on 2026/07/07 -- VISA VIP A status-match guard:
                    // a tier granted by the VISA Tier Processing LPP holds for 1 year from grant
                    // (TierExpirationDate = grant + 1yr, per requirement). While that date has not
                    // passed, the annual evaluation must neither downgrade the member nor re-date
                    // the tier to year-end — skip the member entirely. Once expired, the normal
                    // last-year stay/spend evaluation below applies again.
                    LoyaltyMemberTier currentMemberTier = scope.member.Loyalty_Member_Tier.get(0);
                    Boolean isVisaStatusMatchActive = currentMemberTier.ReasonForChange != null
                        && currentMemberTier.ReasonForChange.contains(LoyaltyMemberTierConstants.REASON_VIPA_STATUS_MATCH)
                        && currentMemberTier.TierExpirationDate != null
                        && currentMemberTier.TierExpirationDate >= System.today();
                    if (isVisaStatusMatchActive) {
                        System.debug('new year evaluation skipped: active VISA VIP A status match until ' + currentMemberTier.TierExpirationDate);
                        continue;
                    }
                    // if calculated tier is lower than current assigned, double check Rongxing Card before downgrade tier
                    if (nextTier.SequenceNumber < currentTierData.SequenceNumber) {
                        System.debug('new year evaluation, downgrade');
                        Date rongxingEndDate = scope.member.Contact.Account.WMPRongxingEndDate__c;
                        if (rongxingEndDate != null) {
                            System.debug('rongxing card found');
                            Date rongxingActivateDate = Date.newInstance(rongxingEndDate.year() - 1, rongxingEndDate.month(), rongxingEndDate.day()).addDays(1);
                            // if Rongxing Card activated in last year, keep T2 at least
                            if (rongxingActivateDate.year() == System.Today().year() - 1) {
                                System.debug('rongxing card activated in last year');
                                updateTier = tier2;
                                expireDate = lastDayOfYear;
                            } 
                            // if no Rongxing car activated last year, downgrade to whatever should be
                            else {
                                System.debug('rongxing card not activated in last year');
                                updateTier = nextTier;
                                expireDate = lastDayOfYear;
                            }
                        } else {
                            System.debug('rongxing card not found, downgrade directly');
                            updateTier = nextTier;
                            expireDate = lastDayOfYear;
                        }
                    } 
                    // keep current tier but extend the expiration date
                    else {
                        System.debug('new year evaluation, keep tier');
                        updateTier = currentTierData;
                        expireDate = lastDayOfYear;
                    }
                }
                // scenario: realtime check-out and recalculate tier, upgrade if needed
                else if (nextTier != null){
                    System.debug('processing realtime evaluation');
                    updateTier = nextTier;
                    expireDate = lastDayOfYear;
                    // Modified by DigitalAlchemy on 2026/07/13 -- BG demo feedback: an upgrade the
                    // member only reached through the fast-track threshold (would NOT have qualified
                    // on the standard stay/spend minimums) is stamped with the dedicated fast-track
                    // reason instead of the generic past-activities one.
                    // Modified by DigitalAlchemy on 2026/07/15 -- null-safe spend check: a null
                    // Spend_Amount__c (account with no processed spend yet, e.g. an import-time
                    // Tier-2 evaluation) means "below the minimum" — in Apex `null < x` is false,
                    // which silently degraded the reason to the generic past-activities one.
                    Boolean isBelowMinimumSpend = totalSpend == null
                        || totalSpend < nextTier.MinimumSpend__c;
                    Boolean isFastTrackUpgrade = isFastTrackActive
                        && nextTier.SequenceNumber == currentTier + 1
                        && nextTier.FastTrackThreshold__c != null
                        && totalStay >= nextTier.FastTrackThreshold__c
                        && totalStay < nextTier.MinimumStay__c
                        && isBelowMinimumSpend;
                    if (isFastTrackUpgrade) {
                        reasonForChange = LoyaltyMemberTierConstants.REASON_VIPB_FAST_TRACK;
                    }
                }

                if (updateTier != null) {
                    // for Rongxing Card activation, only extend expiration date if no tier change
                    if (updateTier.Id == currentTierData.Id) {
                        this.memberTiersToUpdate.add(new LoyaltyMemberTier(
                            Id = scope.member.Loyalty_Member_Tier.get(0).Id, 
                            TierExpirationDate = expireDate
                        ));
                    }
                    else {
                        this.memberTiersToUpdate.add(new LoyaltyMemberTier(
                            Id = scope.member.Loyalty_Member_Tier.get(0).Id, 
                            Name = updateTier.Name,
                            LoyaltyTierId = updateTier.Id, 
                            EffectiveDate = System.Today(),
                            TierExpirationDate = expireDate,
                            ReasonForChange = reasonForChange,
                            TierChangeDate__c = System.Today(),
                            PreviousTierAPIName__C = currentTierData.APIName__c
                        ));
                    }
                }
            }
        }
        /*
        private void calculateNextTier(){
            Date lastDayOfYear = Date.newInstance(System.today().year()+1, 1,1).addDays(-1);
            for(AccountTierChange scope :newAccount){
                if(scope.member!=null){
                    LoyaltyTier currentTierData = scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier;
                    Decimal totalStay   = scope.isNewYearEvaluation?scope.record.Number_of_Stays_Last_Year__c:scope.record.Number_of_Stays__c;
                    Decimal totalSpend  = scope.isNewYearEvaluation?scope.record.Spend_Amount_Last_Year__c:scope.record.Spend_Amount__c;
                    Integer currentTier = scope.isNewYearEvaluation?0:scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier.SequenceNumber;
                    LoyaltyTier nextTier;
                    System.debug('data 1'+JSON.serialize(new Map<String,Object>{
                        'totalStay' => totalStay,
                        'totalSpend' => totalSpend,
                        'currentTier' => currentTier,
                        'this.masterTiers' => this.masterTiers
                    }));
                    for(LoyaltyTier eachTier :this.masterTiers){
                        Boolean isEligibleForStay           = totalStay >= eachTier.MinimumStay__c;
                        Boolean isEligibleForSpend          = totalSpend >= eachTier.MinimumSpend__c;
                        Boolean isCurrentTierUnderThisTier  = currentTier < eachTier.SequenceNumber;

                        if( (isEligibleForSpend || isEligibleForStay) && isCurrentTierUnderThisTier ){
                            nextTier = eachTier;
                        }
                    }
                    System.debug('data 2'+JSON.serialize(new Map<String,Object>{
                        'nextTier' => nextTier
                    }));
                    if(nextTier!=null){
                        this.memberTiersToChange.add(new LoyaltyManagement.ChangeTierInputBuilder()
                                                                        .setLoyaltyProgramMemberId(scope.member.Id)
                                                                        .setProgramName(LoyaltyMembershipSelector.WITH_BANYAN)
                                                                        .setTierGroupName('withBanyan Loyalty Tier Group')
                                                                        .setTargetTierName(nextTier.Name)
                                                                        .setChangeReason('Based on Past Activities or Tier.')
                                                                        .build()
                        );
                        this.memberTiersToUpdate.add( new LoyaltyMemberTier(
                            Id = scope.member.Loyalty_Member_Tier.get(0).Id, 
                            Name = nextTier.Name,
                            LoyaltyTierId = nextTier.Id, 
                            EffectiveDate = System.Today(), 
                            TierExpirationDate = lastDayOfYear,
                            ReasonForChange = 'Based on Past Activities or Tier.',
                            TierChangeDate__c = System.Today(),
                            PreviousTierAPIName__C = currentTierData.APIName__c
                        ));
                    }
                }
            }
        }
        */

        private void doDML(){
            this.updateTier();
        }
        private void updateTier(){
            // if(!this.memberTiersToChange.isEmpty()) this.results = LoyaltyManagement.LoyaltyResources.changeTier(this.memberTiersToChange);
            if(!System.Test.isRunningTest()&&!this.memberTiersToUpdate.isEmpty()) update this.memberTiersToUpdate;
        }
    }
    public virtual class VoucherCreation{
        // scope
        private List<AccountVoucherCreation> newAccount;


        // master data 
        private List<LoyaltyTier> masterTiers;
        private Map<Id, List<LoyaltyTierBenefit>> tierBenefitByTier;
        private List<LoyaltyTierBenefit> scopeTierBenefits;
        private Map<String, VoucherDefinition> voucherDefinitionByName;
        // to be update 
        private List<Voucher> vouchers;

        public VoucherCreation(List<AccountVoucherCreation> scopeAccount){
            this.newAccount = scopeAccount;
            this.vouchers = new List<Voucher>();
        }
        // For executeForTierGrants callers — no Account scope needed when the
        // tiers to grant are already determined (VISA status match).
        public VoucherCreation(){
            this(new List<AccountVoucherCreation>());
        }
        public void execute(){
            this.doQuery();
            this.doCalculateVoucher();
            this.doDML();
        }
        // Issues the MemberAccumulative tier-benefit vouchers for tier grants already
        // determined by the caller — same tier-benefit query, voucher-definition query,
        // voucher construction (addVouchersForTier) and DML as the organic execute()
        // path, minus the stay/spend requalification a status-matched member cannot
        // meet. Added 2026-07-10 for the VISA Tier-3 status match (BG demo feedback).
        public void executeForTierGrants(Map<Id, Set<Id>> tierIdsByMemberId, Map<Id, Id> contactIdByMemberId){
            if (tierIdsByMemberId == null || tierIdsByMemberId.isEmpty()) return;
            this.doQueryTierBenefit();
            this.doQueryVoucherDefinition();
            Date endOfNextYear = Date.newInstance(System.today().year()+2, 1,1).addDays(-1);
            for (Id memberId : tierIdsByMemberId.keySet()) {
                for (Id tierId : tierIdsByMemberId.get(memberId)) {
                    this.addVouchersForTier(tierId, memberId, contactIdByMemberId.get(memberId), endOfNextYear);
                }
            }
            this.doDML();
        }
        private void doQuery(){
            this.queryMasterTier();
            this.doQueryLoyaltyMember();
            this.doQueryTierBenefit();
            this.doQueryVoucherDefinition();
        }
        private void queryMasterTier(){
            this.masterTiers = LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();
        }
        private void doQueryLoyaltyMember(){
            Set<Id> accountIds = new Set<Id>();
            for(AccountVoucherCreation scope : newAccount){
                accountIds.add(scope.record.Id);
            }
            List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(accountIds);
            Map<Id, LoyaltyProgramMember> memberByAccountId = new Map<Id, LoyaltyProgramMember>();
            for(LoyaltyProgramMember member: members){
                memberByAccountId.put(member.Contact.AccountId, member);
            }
            for(AccountVoucherCreation scope : newAccount){
                scope.member = memberByAccountId.get(scope.record.Id);
            }

        }
        private void doQueryTierBenefit(){
            this.tierBenefitByTier = new Map<Id, List<LoyaltyTierBenefit>>();
            this.scopeTierBenefits = new List<LoyaltyTierBenefit>();
            List<LoyaltyTierBenefit> tierBenefits = LoyaltyMembershipSelector.selectAllTierBenefit();
            for(LoyaltyTierBenefit tierBenefit:tierBenefits){
                if(tierBenefit.Benefit.IssueBy__c == 'MemberAccumulative'){
                    this.scopeTierBenefits.add(tierBenefit);
                    if(this.tierBenefitByTier.containsKey(tierBenefit.LoyaltyTierId)){
                        this.tierBenefitByTier.get(tierBenefit.LoyaltyTierId).add(tierBenefit);                    
                    }else{
                        this.tierBenefitByTier.put(tierBenefit.LoyaltyTierId, new List<LoyaltyTierBenefit>{tierBenefit});
                    }
                }
            }
            System.debug('Tier Benefit by tier ID : '+JSON.serialize(this.tierBenefitByTier));
        }
        private void doQueryVoucherDefinition(){
            Set<String> voucherNames = new Set<String>();
            for(LoyaltyTierBenefit tierBenefit :this.scopeTierBenefits){
                voucherNames.add(tierBenefit.Benefit.VoucherName__c);
            }
            List<VoucherDefinition> voucherDefinitions = LoyaltyMembershipSelector.selectVoucherDefinitionByName(voucherNames);
            this.voucherDefinitionByName = new Map<String, VoucherDefinition>();
            for(voucherDefinition eachV : voucherDefinitions){
                this.voucherDefinitionByName.put(eachV.Name ,eachV);
            }
        }

        // 2026.05.28, NTT DATA revise the logic for WeChat Mini Program Integration project
        // add Rongxing Card logic. after activate Rongxing card, the member will be upgarded to Tier 2 if current tier is 1
        // so Tier 2 related voucher should be issued as part of Rongxing Card activation.
        /*
        private void doCalculateVoucher(){
            Date endOfNextYear = Date.newInstance(System.today().year()+2, 1,1).addDays(-1);

            // each scope record.
            for(AccountVoucherCreation scope :newAccount){
                if(scope.member!=null){
                    Decimal totalStay   = scope.record.Number_of_Stays__c;
                    Decimal totalSpend  = scope.record.Spend_Amount__c;
                    // fix this, calculate current tier by old total stay, old total spend not current tier in member 
                    // for case new year evaluation
                    Integer currentTier = scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier.SequenceNumber;
                    
                    LoyaltyTier nextTier;

                    // compare to each tier
                    for(LoyaltyTier eachTier :this.masterTiers){
                        Boolean isEligibleForStay           = totalStay >= eachTier.MinimumStay__c;
                        Boolean isEligibleForSpend          = totalSpend >= eachTier.MinimumSpend__c;
                        Boolean isCurrentTierUnderThisTier  = currentTier < eachTier.SequenceNumber;

                        if( (isEligibleForSpend || isEligibleForStay) && isCurrentTierUnderThisTier ){
                            List<LoyaltyTierBenefit> thisTierBenefits = this.tierBenefitByTier.get(eachTier.Id);
                            System.debug('THIS Tier Benefit : '+JSON.serialize(thisTierBenefits));

                            // get benefit of each tier
                            for(LoyaltyTierBenefit benefit: thisTierBenefits){
                                Boolean isVoucherValid = voucherDefinitionByName.containsKey(benefit.Benefit.VoucherName__c);
                                Integer numberOfVoucher = 0;
                                if(benefit.Benefit.NoOfVoucherType__c == 'Fixed'){
                                    numberOfVoucher = benefit.Benefit.NoOfVoucherFixed__c!=null?Integer.valueOf(benefit.Benefit.NoOfVoucherFixed__c):0;
                                }else if(benefit.Benefit.NoOfVoucherType__c == 'Dynamic' && benefit.Benefit.NoOfVoucherProcessBy__c == 'MemberTierLevel'){
                                    numberOfVoucher = benefit.NoOfVouchers__c!= null ?Integer.valueOf(benefit.NoOfVouchers__c):0;
                                }

                                if(isVoucherValid){
                                    for(Integer i=0;i<numberOfVoucher;i++){
                                        this.vouchers.add(
                                                        new Voucher(
                                                            ContactId = scope.member.ContactId, 
                                                            EffectiveDate = System.Today(),
                                                            ExpirationDate = endOfNextYear, 
                                                            LoyaltyProgramMemberId = scope.member.Id, 
                                                            VoucherDefinitionId = voucherDefinitionByName.get(benefit.Benefit.VoucherName__c).Id
                                                        )
                                                    );
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        */

        private void doCalculateVoucher(){
            Date endOfNextYear = Date.newInstance(System.today().year()+2, 1,1).addDays(-1);

            // each scope record.
            for(AccountVoucherCreation scope :newAccount){
                if (scope.member == null) {
                    return;
                }

                // all upgraded tiers (caused by stay or spend change / rongxing activation tier changel)
                Set<Id> upgradeTiersId = new Set<Id>();

                Integer currentTier = scope.member.Loyalty_Member_Tier.get(0).LoyaltyTier.SequenceNumber;
                LoyaltyTier tier2 = null;
                // step 1, as-is logic, upgarded tiers due to stay / spend change
                Decimal totalStay   = scope.record.Number_of_Stays__c;
                Decimal totalSpend  = scope.record.Spend_Amount__c;
                for(LoyaltyTier eachTier :this.masterTiers){
                    Boolean isEligibleForStay           = totalStay >= eachTier.MinimumStay__c;
                    Boolean isEligibleForSpend          = totalSpend >= eachTier.MinimumSpend__c;
                    Boolean isCurrentTierUnderThisTier  = currentTier < eachTier.SequenceNumber;
                    if ((isEligibleForSpend || isEligibleForStay) && isCurrentTierUnderThisTier) {
                        upgradeTiersId.add(eachTier.Id);
                    }
                    if (tier2 == null && eachTier.SequenceNumber == 2) {
                        tier2 = eachTier;
                    }
                }
                // step 2, new logic, upgarded tier due to Rongxing Card activation
                if (currentTier == 1 && scope.record.WMPRongxingEndDate__c != scope.oldRecord.WMPRongxingEndDate__c) {
                    upgradeTiersId.add(tier2.Id);
                }

                if (upgradeTiersId.size() == 0) {
                    return;
                }

                for (Id tierId : upgradeTiersId) {
                    this.addVouchersForTier(tierId, scope.member.Id, scope.member.ContactId, endOfNextYear);
                } // end loop for member upgraded tiers
            } // end loop scope
        }

        // Builds this.vouchers entries for one tier's MemberAccumulative benefits.
        // Extracted verbatim from doCalculateVoucher (2026-07-10) so the organic
        // stay/spend path and executeForTierGrants share the same construction logic.
        private void addVouchersForTier(Id tierId, Id memberId, Id contactId, Date endOfNextYear){
            List<LoyaltyTierBenefit> thisTierBenefits = this.tierBenefitByTier.get(tierId);
            System.debug('THIS Tier Benefit : '+JSON.serialize(thisTierBenefits));
            if (thisTierBenefits == null) {
                return;
            }

            // get benefit of each tier
            for (LoyaltyTierBenefit benefit: thisTierBenefits) {
                if (!voucherDefinitionByName.containsKey(benefit.Benefit.VoucherName__c)) {
                    continue;
                }

                Integer numberOfVoucher = 0;
                if (benefit.Benefit.NoOfVoucherType__c == 'Fixed') {
                    numberOfVoucher = benefit.Benefit.NoOfVoucherFixed__c != null ? Integer.valueOf(benefit.Benefit.NoOfVoucherFixed__c) : 0;
                } else if (benefit.Benefit.NoOfVoucherType__c == 'Dynamic' && benefit.Benefit.NoOfVoucherProcessBy__c == 'MemberTierLevel') {
                    numberOfVoucher = benefit.NoOfVouchers__c != null ? Integer.valueOf(benefit.NoOfVouchers__c) : 0;
                }

                for(Integer i = 0; i < numberOfVoucher; i++) {
                    this.vouchers.add(
                        new Voucher(
                            ContactId = contactId,
                            EffectiveDate = System.Today(),
                            ExpirationDate = endOfNextYear,
                            LoyaltyProgramMemberId = memberId,
                            VoucherDefinitionId = voucherDefinitionByName.get(benefit.Benefit.VoucherName__c).Id
                        )
                    );
                } // end loop for all vouchers of the tier
            }
        }

        private void doDML(){
            this.doInsertVoucher();
        }
        private void doInsertVoucher(){
            System.debug('Voucher to be create :'+JSON.serialize(this.vouchers));
            if(!this.vouchers.isEmpty()) insert this.vouchers;
        }
        
    }

    public class AccountTierChange{
        public Account record;
        public Boolean isNewYearEvaluation;
        public Boolean isActivateRongxingCard;

        private LoyaltyProgramMember member;
        public AccountTierChange(Account scopeAccount, Boolean isEvaluation, Boolean isActivateRongxingCard){
            this.record = scopeAccount; 
            this.isNewYearEvaluation = isEvaluation;
            this.isActivateRongxingCard = isActivateRongxingCard;
        }
    }
    public class AccountVoucherCreation{
        public Account record;
        public Account oldRecord;
        private LoyaltyProgramMember member;
        public AccountVoucherCreation(Account scopeAccount,Account oldAccount){
            this.record = scopeAccount; 
            this.oldRecord = oldAccount;
        }
    }
    // this need Id of reservation ... so, if use in trigger, must be in after insert or update
    // get only when MemberStatus__c change to Active
    public class VoucherCreationByReservation{
        
        private List<LoyaltyProgramMember>  members; 
        private Map<Id, LoyaltyMemberTier>  memberTierByMember; // by member id
        private Map<Id, List<LoyaltyTierBenefit>> tierBenefitsByTier;
        private Map<String, VoucherDefinition>      voucherByName;
        private Map<Id, List<BenefitFacility__c>>   benefitFacilityByBenefitId;
        private Map<Id, List<Reservation__c>> scopeReservations;

        private Map<String, Set<String>> propertyFacilityByProperty;
        private List<Id> scopeIds; // contact id
        private List<Voucher> voucherToBeCreate;
        // Reservations that produced at least one voucher this run — flagged
        // Instant_Perk_Vouchers_Issued__c = true in doDML (once-only guard, Weber 2026-07-16)
        private Map<Id, Reservation__c> reservationsToFlag;
        public VoucherCreationByReservation(List<LoyaltyProgramMember> scopeMembers){
            this.members = scopeMembers;
        }
        
        public void execute(){
            this.prepareData();
            this.doCalculateVoucher();
            this.doDML();
        }
        @TestVisible
        private void prepareData(){
            this.getLoyaltyMemberTier();
            this.getLoyaltyTierBenefit();
            this.getVoucherDefinition();
            this.getBenefitFacility();
            this.getScopeReservation();
            this.getPropertyFacility();
        }
        /** getLoyaltyProgramMember : to query LoyaltyProgramMember  
        *   need to query this because we need 
        *   1. ContactId 
        *   2. LoyaltyTierBenefit (from each member) -> to see if need to create voucher or not 
        *   3. Voucher Definition from voucher benefit 
        *   4. BenefitFacility__c from LoyaltyTierBenefit 
        *   5. Property Facility from property 
        *   6. -> to create voucher, need reservation.Arrival_Date__c
        */
        private void getLoyaltyMemberTier(){
            this.memberTierByMember = new Map<Id, LoyaltyMemberTier>();
            Set<Id> memberIds = new Set<Id>();
            for(LoyaltyProgramMember member :this.members){
                memberIds.add(member.Id);
            }
            this.memberTierByMember = LoyaltyMembershipSelector.selectLoyaltyMemberTierByMemberId(memberIds);
        }
        private void getLoyaltyTierBenefit(){
            Set<Id> tierIds = new Set<Id>();
            for(LoyaltyMemberTier memberTier :this.memberTierByMember.values()){
                tierIds.add(memberTier.LoyaltyTierId);
            }
            List<LoyaltyTierBenefit> benefits = LoyaltyMembershipSelector.selectEligibleTierBenefit(tierIds);
            this.tierBenefitsByTier = new Map<Id, List<LoyaltyTierBenefit>>();
            for(LoyaltyTierBenefit eachBenefit: benefits){
                if(this.tierBenefitsByTier.containsKey(eachBenefit.LoyaltyTierId)){
                    this.tierBenefitsByTier.get(eachBenefit.LoyaltyTierId).add(eachBenefit);
                }else{
                    this.tierBenefitsByTier.put(eachBenefit.LoyaltyTierId, new List<LoyaltyTierBenefit>{eachBenefit});
                }
            }
        }
        private void getVoucherDefinition(){
            Set<String> voucherNames = new Set<String>();
            for(List<LoyaltyTierBenefit> tierBenefits :this.tierBenefitsByTier.values()){
                for(LoyaltyTierBenefit tierBenefit:tierBenefits){
                    if(tierBenefit.Benefit.IssueBy__c == 'MemberStay'){
                        voucherNames.add(tierBenefit.Benefit.VoucherName__c);
                    }
                }
            }
            this.voucherByName = new Map<String, VoucherDefinition>();
            List<VoucherDefinition> voucherDefinitions = LoyaltyMembershipSelector.selectVoucherDefinitionByName(voucherNames);
            for(voucherDefinition eachV : voucherDefinitions){
                this.voucherByName.put(eachV.Name ,eachV);
            }
        }
        private void getBenefitFacility(){
            this.benefitFacilityByBenefitId = new Map<Id, List<BenefitFacility__c>>(); 
            Set<Id> benefitIds = new Set<Id>();
            for(List<LoyaltyTierBenefit> tierBenefits :this.tierBenefitsByTier.values()){
                for(LoyaltyTierBenefit tierBenefit:tierBenefits){
                    if(tierBenefit.Benefit.IssueBy__c == 'MemberStay'){
                        benefitIds.add(tierBenefit.BenefitId);
                    }
                }
            }
            List<BenefitFacility__c> benefitFacilities = LoyaltyMembershipSelector.selectBenefitFacility(benefitIds);
            for(BenefitFacility__c eachFacility: benefitFacilities){
                if(this.benefitFacilityByBenefitId.containsKey(eachFacility.Benefit__c)){
                    this.benefitFacilityByBenefitId.get(eachFacility.Benefit__c).add(eachFacility);
                }else{
                    this.benefitFacilityByBenefitId.put(eachFacility.Benefit__c, new List<BenefitFacility__c>{eachFacility});
                }
            }
        }
        private void getScopeReservation(){
            Set<Id> contactIds = new Set<Id>();
            for(LoyaltyProgramMember member :this.members){
                contactIds.add(member.ContactId);
            }
            scopeReservations = ReservationSelector.selectQualifyCheckInReservationByContactIds(contactIds);
        }
        private void getPropertyFacility(){
            Set<String>  hotelIds = new Set<String>();
            for(List<Reservation__c> reservations :this.scopeReservations.values()){
                for(Reservation__c resv:reservations){
                    hotelIds.add(resv.Property__r.Hotel_Id__c);
                }
            }
            List<PropertyFacility__c> facilityAvailable = PropertySelector.selectAvailableFacilityByHotelId(hotelIds);
            this.propertyFacilityByProperty = new Map<String, Set<String>>();
            for(PropertyFacility__c facility :facilityAvailable){
                if(this.propertyFacilityByProperty.containsKey(facility.Property__r.Hotel_Id__c)){
                    this.propertyFacilityByProperty.get(facility.Property__r.Hotel_Id__c).add(facility.FacilityName__c);
                }else{
                    this.propertyFacilityByProperty.put(facility.Property__r.Hotel_Id__c, new Set<String>{facility.FacilityName__c});
                }
            }
        }

        @TestVisible
        private void doCalculateVoucher(){
            this.voucherToBeCreate = new List<Voucher>();
            this.reservationsToFlag = new Map<Id, Reservation__c>();
            for(LoyaltyProgramMember member :this.members){
                LoyaltyMemberTier thisTier = this.memberTierByMember.get(member.Id);
                List<LoyaltyTierBenefit> benefits = this.tierBenefitsByTier.get(thisTier!=null?thisTier.LoyaltyTierId:null);
                if(benefits == null ) benefits = new List<LoyaltyTierBenefit>();
                for(Reservation__c resv:this.scopeReservations.containsKey(member.ContactId)?this.scopeReservations.get(member.ContactId):new List<Reservation__c>()){

                    // find scope benefit

                    for(LoyaltyTierBenefit benefit:benefits){
                        Boolean isHaveAllFacility = true;
                        Boolean isFoundVoucherDefinition = this.voucherByName.containsKey(benefit.Benefit.VoucherName__c);
                        List<BenefitFacility__c> facilitiesRequired = benefitFacilityByBenefitId.containsKey(benefit.BenefitId)?benefitFacilityByBenefitId.get(benefit.BenefitId):new List<BenefitFacility__c>();
                        for(BenefitFacility__c requireFacility : facilitiesRequired){
                            isHaveAllFacility = isHaveAllFacility && !this.propertyFacilityByProperty.get(resv.Property__r.Hotel_Id__c).contains(requireFacility.FacilityName__c);
                        }
                        if(isHaveAllFacility && isFoundVoucherDefinition ){
                            Integer numberOfVoucher = getNumberOfVoucher(benefit.Benefit.NoOfVoucherType__c,benefit.Benefit.NoOfVoucherProcessBy__c,resv,benefit);

                            for(Integer i=0;i<numberOfVoucher;i++){
                                this.voucherToBeCreate.add(createVoucher(member.ContactId,member.Id, resv,benefit.Benefit.VoucherName__c ));
                                //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber):
                                //remember every reservation that yielded a voucher so doDML can flag it
                                this.reservationsToFlag.put(resv.Id, new Reservation__c(
                                    Id = resv.Id,
                                    Instant_Perk_Vouchers_Issued__c = true
                                ));
                            }

                        }
                    }
                }
            }
        }
        @TestVisible
        private void doDML(){
            if(!Test.isRunningTest() && !voucherToBeCreate.isEmpty()) insert voucherToBeCreate;
            //Modified by DigitalAlchemy on 2026/07/16 -- instant-perk once-only guard (Weber): mark the
            //reservations whose vouchers were issued so neither issuance path (check-in event or member
            //activation) can create the set a second time. Runs in tests so the flag is assertable.
            if(this.reservationsToFlag != null && !this.reservationsToFlag.isEmpty()){
                DatabaseUtils.updateSObjects(this.reservationsToFlag.values(), false);
            }
        }
        @TestVisible
        private Integer getNumberOfVoucher(String noOfVoucherType,String processBy,Reservation__c resv,LoyaltyTierBenefit tierBenefit){
            Integer numberOfVoucher = 0;
            if(noOfVoucherType == 'Fixed'){
                if(tierBenefit!=null) numberOfVoucher = Integer.valueOf(tierBenefit.Benefit.NoOfVoucherFixed__c);
            }else if(noOfVoucherType == 'Dynamic' && processBy == 'NoOfNightStay'){
                if(resv!=null) numberOfVoucher = Integer.valueOf(resv.Adult_Count__c+resv.Child_Count__c);
            }else if(noOfVoucherType == 'Dynamic' && processBy == 'MemberTierLevel'){
                if(tierBenefit!=null) numberOfVoucher = Integer.valueOf(tierBenefit.NoOfVouchers__c);
            }
            return numberOfVoucher;
        }
        @TestVisible 
        private Voucher createVoucher(Id contactId,Id memberId, Reservation__c resv,String voucherName){
            return new Voucher(
                    ContactId = contactId, 
                    EffectiveDate = resv.Arrival_Date__c,
                    ExpirationDate = resv.Departure_Date__c.addDays(1), 
                    LoyaltyProgramMemberId = memberId, 
                    VoucherDefinitionId = this.voucherByName.containsKey(voucherName)?this.voucherByName.get(voucherName).Id:null,
                    Reservation__c = resv.Id
                );
        }


    }
}
@isTest 
public class LoyaltyMembershipSelectorTest {
    public virtual class LoyaltyMembershipSelectorMock implements LoyaltyMembershipSelector.ILoyaltyMembershipSelector{
        public virtual LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId){
            return new LoyaltyProgramMember();
        }
        public virtual LoyaltyProgramMember selectLoyaltyProgramMember(Id contactId){
            return new LoyaltyProgramMember();
        }
        public virtual List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByIds(Set<Id> memberIds){
            return new List<LoyaltyProgramMember>();
        }

        public virtual List<LoyaltyProgramMember> selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds){
            return new List<LoyaltyProgramMember>();
        }
        public virtual LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId){
            return new LoyaltyProgramMember();
        }
        public virtual LoyaltyMemberTier selectLoyaltyMemberTier(Id loyaltyMemberId){
            return new LoyaltyMemberTier();
        }
        public virtual LoyaltyProgram selectLoyaltyProgram(String programName){
            return new LoyaltyProgram();
        }
        public virtual List<LoyaltyProgramMember> selectReservationMember(String firstName, String lastName, String email){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectMemberByName(String firstName, String lastName){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectMemberByEmail(String email){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectMemberByPhone(String phone){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectMemberByMemberId(String memberId){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<LoyaltyProgramMember> selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate){
            return new List<LoyaltyProgramMember>();
        }
        public virtual List<AggregateResult> countNumberOfEnrolByProperty(String propertyId, Date sinceDate){
            return new List<AggregateResult>();
        }
        public virtual List<AggregateResult> getEnrollmentByPropertyMTD(Integer limitNumber){
            return new List<AggregateResult>();
        }
        public virtual List<Voucher> selectVoucherByAccountId(Id accountId){
            return new List<Voucher>();
        }
        public virtual List<Voucher> selectAvailableVoucherByAccountId(Id accountId){
            return new List<Voucher>();
        }
        public virtual List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
            return new List<Voucher>();
        }
        public virtual List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames){
            return new List<VoucherDefinition>();
        }
        public virtual List<LoyaltyTier> selectLoyaltyTierWithBANYAN(){
            return new List<LoyaltyTier>();
        }
        public virtual List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds){
            return new List<LoyaltyTier>();
        }

        public virtual List<MemberBenefit> selectMemberBenefit(Id accountId){
            return new List<MemberBenefit>();
        }
        public virtual List<LoyaltyTierBenefit> selectAllTierBenefit(){
            return new List<LoyaltyTierBenefit>();
        }
        public virtual List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds){
            return new List<LoyaltyTierBenefit>();
        }
        public virtual List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds){
            return new List<BenefitFacility__c>();
        }
        public virtual Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds){
            return new Map<Id, LoyaltyMemberTier>();
        }
        public virtual List<LoyaltyMemberTier> selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds){
            return new List<LoyaltyMemberTier>();
        }
        public virtual Integer getLatestMembershipNumber(){
            return 1;
        }
        public virtual List<JournalType> selectJournalType(Set<String> journalTypes){
            return new List<JournalType>();
        }
        public virtual List<JournalSubType> selectJournalSubType(Set<String> journalSubTypes){
            return new List<JournalSubType>();
        }
        public virtual Database.QueryLocator selectMembersWithExpiredVisaBenefits(){
            return Database.getQueryLocator([SELECT Id FROM LoyaltyProgramMember WHERE Id = null]);
        }
    }

    @isTest 
    static void selectLoyaltyProgramMember(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMember(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMember(null);
    }
    @isTest 
    static void selectLoyaltyMemberTier(){
        LoyaltyMembershipSelector.selectLoyaltyMemberTier(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyMemberTier(null);
    }
    @isTest 
    static void selectMemberByName(){
        LoyaltyMembershipSelector.selectMemberByName('','');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberByName('','');
    }
    @isTest 
    static void selectMemberByEmail(){
        LoyaltyMembershipSelector.selectMemberByEmail('');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberByEmail('');
    }
    @isTest 
    static void selectMemberByPhone(){
        LoyaltyMembershipSelector.selectMemberByPhone('');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberByPhone('');
    }
    @isTest 
    static void selectMemberByMemberId(){
        LoyaltyMembershipSelector.selectMemberByMemberId('');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberByMemberId('');
    }
    @isTest
    static void selectVoucherByAccountId(){
        LoyaltyMembershipSelector.selectVoucherByAccountId(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectVoucherByAccountId(null);
    }
    @isTest
    static void selectLoyaltyProgramMemberFromAccountId(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(null);
    }
    @isTest
    static void selectLoyaltyProgramMemberByContactIds(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByContactIds(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByContactIds(new Set<Id>());
    }
    @isTest
    static void selectLoyaltyProgramMemberByAccountIds(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(new Set<Id>());
    }
    @isTest
    static void selectLoyaltyProgramMemberByMemberId(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(null);
    }
    @isTest
    static void selectLoyaltyProgram(){
        LoyaltyMembershipSelector.selectLoyaltyProgram('');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgram('');
    }
    @isTest
    static void selectMemberEnrolByPropertyAndDate(){
        LoyaltyMembershipSelector.selectMemberEnrolByPropertyAndDate('', Date.today());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberEnrolByPropertyAndDate('', Date.today());
    }
    @isTest
    static void getEnrollmentByPropertyMTD(){
        LoyaltyMembershipSelector.getEnrollmentByPropertyMTD(10);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.getEnrollmentByPropertyMTD(10);
    }
    @isTest
    static void selectAvailableVoucherByAccountId(){
        LoyaltyMembershipSelector.selectAvailableVoucherByAccountId(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectAvailableVoucherByAccountId(null);
    }
    @isTest
    static void searchVoucherByVoucherNumber(){
        LoyaltyMembershipSelector.searchVoucherByVoucherNumber('');

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.searchVoucherByVoucherNumber('');
    }
    @isTest
    static void selectVoucherDefinitionByName(){
        LoyaltyMembershipSelector.selectVoucherDefinitionByName(new Set<String>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectVoucherDefinitionByName(new Set<String>());
    }
    @isTest
    static void selectLoyaltyTierWithBANYAN(){
        LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();
    }
    @isTest
    static void selectMemberBenefit(){
        LoyaltyMembershipSelector.selectMemberBenefit(null);

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectMemberBenefit(null);
    }
    @isTest
    static void selectAllTierBenefit(){
        LoyaltyMembershipSelector.selectAllTierBenefit();

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectAllTierBenefit();
    }
    @isTest
    static void selectEligibleTierBenefit(){
        LoyaltyMembershipSelector.selectEligibleTierBenefit(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectEligibleTierBenefit(new Set<Id>());
    }
    @isTest
    static void selectBenefitFacility(){
        LoyaltyMembershipSelector.selectBenefitFacility(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectBenefitFacility(new Set<Id>());
    }
    @isTest
    static void getLatestMembershipNumber(){
        LoyaltyMembershipSelector.getLatestMembershipNumber();

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.getLatestMembershipNumber();
    }

    @isTest 
    static void selectJournalType(){
        LoyaltyMembershipSelector.selectJournalType(new Set<String>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectJournalType(new Set<String>());
    }
    @isTest 
    static void selectJournalSubType(){
        LoyaltyMembershipSelector.selectJournalSubType(new Set<String>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectJournalSubType(new Set<String>());
    }
    @isTest 
    static void selectLoyaltyProgramMemberByIds(){
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByIds(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyProgramMemberByIds(new Set<Id>());
    }
    @isTest 
    static void selectLoyaltyMemberTierByMemberId(){
        LoyaltyMembershipSelector.selectLoyaltyMemberTierByMemberId(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyMemberTierByMemberId(new Set<Id>());
    }
    @isTest
    static void selectLoyaltyMemberTiers(){
        LoyaltyMembershipSelector.selectLoyaltyMemberTiers(new Set<Id>());

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        LoyaltyMembershipSelector.selectLoyaltyMemberTiers(new Set<Id>());
    }
    @isTest
    static void getEnrollmentByPropertyMTD_excludesWB10MigratedMembers(){
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel WB10 Exclusion MTD',
            Hotel_Id__c = 'HOTELWB2',
            PMSHotelId__c = 'HOTELWB2'
        );
        insert property;

        List<Account> accounts = TestDataFactory.createPersonAccounts(2, true);
        List<Id> contactIds = new List<Id>();
        for (Account acc : [SELECT PersonContactId FROM Account WHERE Id IN :accounts]) {
            contactIds.add(acc.PersonContactId);
        }

        List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>{
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[0],
                MembershipNumber = 'WB10000002',
                MemberStatus = 'Active',
                EnrollmentDate = Date.today(),
                RegisterProperty__c = property.Id
            ),
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[1],
                MembershipNumber = 'WB260098',
                MemberStatus = 'Active',
                EnrollmentDate = Date.today(),
                RegisterProperty__c = property.Id
            )
        };
        insert members;

        Test.startTest();
        List<AggregateResult> results = LoyaltyMembershipSelector.getEnrollmentByPropertyMTD(10);
        Test.stopTest();

        Integer totalForProperty = 0;
        for (AggregateResult ar : results) {
            if (property.Name == (String) ar.get('hotelName')) {
                totalForProperty = (Integer) ar.get('total');
            }
        }
        Assert.areEqual(1, totalForProperty,
            'WB10-prefixed legacy WeChat migration member should be excluded from the MTD property enrollment chart');
    }

    @isTest
    static void countNumberOfEnrolByProperty_excludesWB10MigratedMembers(){
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel WB10 Exclusion Count',
            Hotel_Id__c = 'HOTELWB4',
            PMSHotelId__c = 'HOTELWB4'
        );
        insert property;

        List<Account> accounts = TestDataFactory.createPersonAccounts(2, true);
        List<Id> contactIds = new List<Id>();
        for (Account acc : [SELECT PersonContactId FROM Account WHERE Id IN :accounts]) {
            contactIds.add(acc.PersonContactId);
        }

        Date today = Date.today();
        List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>{
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[0],
                MembershipNumber = 'WB10000004',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterProperty__c = property.Id
            ),
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[1],
                MembershipNumber = 'WB260096',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterProperty__c = property.Id
            )
        };
        insert members;

        Test.startTest();
        List<AggregateResult> perPropertyResults = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(property.Hotel_Id__c, today.toStartOfMonth());
        List<AggregateResult> orgWideResults = LoyaltyMembershipSelector.countNumberOfEnrolByProperty(null, today.toStartOfMonth());
        Test.stopTest();

        Assert.areEqual(1, (Integer) perPropertyResults[0].get('total'),
            'WB10-prefixed legacy WeChat migration member should be excluded from the per-property signup count');
        Assert.areEqual(1, (Integer) orgWideResults[0].get('total'),
            'WB10-prefixed legacy WeChat migration member should be excluded from the org-wide signup count');
    }

}
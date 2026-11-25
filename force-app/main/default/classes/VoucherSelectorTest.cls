/**
 * Test coverage for VoucherSelector and the shared VoucherSelectorMock used across suites.
 *
 * History:
 * 2026-07-17: DigitalAlchemy
 * Added history block. Covered previously-untested selectVoucherDefinitionByName,
 * countIssuedByDefinitionId, and selectByMemberIdsAndDefinitionNames wrapper + real-impl
 * paths (66% -> full coverage); added non-empty-set branch coverage for
 * selectVoucherDefinitionByIds and selectByMemberIdsAndDefinitionNames using fake Ids.
 *
 * 2026-07-20: DigitalAlchemy
 * Removed selectLatestNumberByPrefix (mock method + its direct test) — the unlocked
 * MAX()+1 query was retired from VoucherSelector as part of the permanent voucher-code
 * duplication fix; number generation now goes through SequenceNumberSelector.
 *
 * 2026-07-22: DigitalAlchemy
 * Added selectVoucherByReservationIds_nullIdInSet_returnsEmpty and
 * _validId_returnsMatchingVoucher — real-record regression tests for the null-Id
 * defence-in-depth guard added to VoucherSelectorImpl.selectVoucherByReservationIds().
 *
 * 2026-08-20: DigitalAlchemy
 * Added selectVoucherDefinitionByCodePrefix mock/test coverage; renamed
 * selectByMemberIdsAndDefinitionNames coverage to selectByMemberIdsAndDefinitionCodePrefixes
 * (VoucherSelector's VISA lookups switched from the drift-prone Name field to CodePrefix).
 */
@isTest
public class VoucherSelectorTest {
    // Helper to generate fake Ids for the non-empty-collection query branches below.
    private static Integer fakeIdCount = 0;
    private static Id generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdSuffix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length()) + fakeIdCount;
        return Id.valueOf(keyPrefix + fakeIdSuffix);
    }
    public virtual class VoucherSelectorMock implements VoucherSelector.IVoucherSelector{
        public virtual List<Voucher> selectVoucherByAccountId(Id accountId){
            return new List<Voucher>();
        }
        public virtual List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
            return new List<Voucher>();
        }
        public virtual List<Voucher> selectVoucherByReservationIds(Set<Id> reservationIds){
            return new List<Voucher>();
        }
        public virtual List<Voucher> selectVoucherByMemberIds(Set<Id> memberIds){
            return new List<Voucher>();
        }
        public virtual List<VoucherVerification__c> selectActiveVoucherVerification(Id voucherId){
            return new List<VoucherVerification__c>();
        }
        public virtual List<VoucherDefinition> selectVoucherDefinitionByIds(Set<Id> voucherDefinitionIds){
            return new List<VoucherDefinition>();
        }
        public virtual Voucher selectVoucherById(Id voucherId){
            return new Voucher();
        }
        public virtual VoucherDefinition selectVoucherDefinitionByName(String name){
            return null;
        }
        public virtual VoucherDefinition selectVoucherDefinitionByCodePrefix(String codePrefix){
            return null;
        }
        public virtual Integer countIssuedByDefinitionId(Id definitionId){
            return 0;
        }
        public virtual Database.QueryLocator selectVouchersForExpiration(){
            return Database.getQueryLocator([SELECT Id FROM Voucher WHERE Id = null]);
        }
        public virtual List<Voucher> selectByMemberIdsAndDefinitionCodePrefixes(Set<Id> memberIds, Set<String> codePrefixes){
            return new List<Voucher>();
        }
    }
    @isTest
    static void selectVoucherByAccountId(){
        VoucherSelector.selectVoucherByAccountId(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherByAccountId(null);
    }
    @isTest
    static void searchVoucherByVoucherNumber(){
        VoucherSelector.searchVoucherByVoucherNumber('');

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.searchVoucherByVoucherNumber('');
    }
    @isTest
    static void selectVoucherByReservationIds(){
        VoucherSelector.selectVoucherByReservationIds(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherByReservationIds(null);
    }
    // Defence-in-depth regression test: a Set<Id> containing only null must never resolve to
    // 'WHERE Reservation__c IN (null)', which previously matched every unlinked Voucher org-wide.
    @isTest
    static void selectVoucherByReservationIds_nullIdInSet_returnsEmpty(){
        Contact testContact = new Contact(LastName = 'SelectorNullGuard');
        insert testContact;
        LoyaltyProgram program = new LoyaltyProgram(Name = 'Test Program');
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = testContact.Id, MemberStatus = 'Active', MembershipNumber = 'SNG-001',
            EnrollmentDate = System.today(), ProgramId = program.Id
        );
        insert member;
        VoucherDefinition def = new VoucherDefinition(
            Name = 'SelectorNullGuard Def', CodePrefix = 'SNG', CodeSuffix = '',
            AutogeneratedCodeLength = 9, EffectiveDate = System.today(), Type = 'FixedValue',
            ExpirationType = 'Period', ExpirationPeriod = 12, ExpirationPeriodUnit = 'Months',
            FaceValue = 1
        );
        insert def;
        // Unlinked voucher — Reservation__c left blank, mirroring member-issued/comp-night vouchers.
        Voucher unlinked = new Voucher(
            VoucherDefinitionId = def.Id, LoyaltyProgramMemberId = member.Id,
            EffectiveDate = System.today(), ExpirationDate = System.today().addYears(1),
            Status = VoucherConstants.STATUS_ISSUED, VoucherCode = 'SNG00000001'
        );
        insert unlinked;

        Test.startTest();
        List<Voucher> result = VoucherSelector.selectVoucherByReservationIds(new Set<Id>{ null });
        Test.stopTest();

        Assert.areEqual(0, result.size(),
            'A null reservation Id must never resolve to every unlinked Voucher org-wide');
    }
    // Confirms the null-stripping guard does not break the legitimate lookup path.
    @isTest
    static void selectVoucherByReservationIds_validId_returnsMatchingVoucher(){
        Property__c property = new Property__c(Name = 'SNG Property', Hotel_Id__c = 'SNGHOTEL', PMSHotelId__c = 'SNGHOTEL');
        insert property;
        Reservation__c reservation = new Reservation__c(
            Property__c = property.Id,
            Reservation_Status__c = 'Checked In',
            Arrival_Date__c = Date.today(),
            Departure_Date__c = Date.today().addDays(1),
            Guest_First_Name__c = 'John',
            Guest_Last_Name__c = 'Doe',
            combinedKey__c = 'TEST-RES-SELECTOR-001'
        );
        insert reservation;

        Contact testContact = new Contact(LastName = 'SelectorValidGuard');
        insert testContact;
        LoyaltyProgram program = new LoyaltyProgram(Name = 'Test Program');
        insert program;
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ContactId = testContact.Id, MemberStatus = 'Active', MembershipNumber = 'SVG-001',
            EnrollmentDate = System.today(), ProgramId = program.Id
        );
        insert member;
        VoucherDefinition def = new VoucherDefinition(
            Name = 'SelectorValidGuard Def', CodePrefix = 'SVG', CodeSuffix = '',
            AutogeneratedCodeLength = 9, EffectiveDate = System.today(), Type = 'FixedValue',
            ExpirationType = 'Period', ExpirationPeriod = 12, ExpirationPeriodUnit = 'Months',
            FaceValue = 1
        );
        insert def;
        Voucher linked = new Voucher(
            VoucherDefinitionId = def.Id, LoyaltyProgramMemberId = member.Id, Reservation__c = reservation.Id,
            EffectiveDate = System.today(), ExpirationDate = System.today().addYears(1),
            Status = VoucherConstants.STATUS_ISSUED, VoucherCode = 'SVG00000001'
        );
        insert linked;

        Test.startTest();
        List<Voucher> result = VoucherSelector.selectVoucherByReservationIds(new Set<Id>{ reservation.Id });
        Test.stopTest();

        Assert.areEqual(1, result.size(), 'The null-stripping guard must not affect a valid reservation Id lookup');
        Assert.areEqual(linked.Id, result.get(0).Id, 'The linked voucher should be returned');
    }
    @isTest
    static void selectVoucherByMemberIds(){
        VoucherSelector.selectVoucherByMemberIds(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherByMemberIds(null);
    }
    @isTest
    static void selectActiveVoucherVerification(){
        VoucherSelector.selectActiveVoucherVerification(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectActiveVoucherVerification(null);
    }
    @isTest
    static void selectVoucherDefinitionByIds(){
        VoucherSelector.selectVoucherDefinitionByIds(null);
        // Non-empty set exercises the dynamic SOQL branch (past the null/empty guard).
        VoucherSelector.selectVoucherDefinitionByIds(new Set<Id>{ generateFakeId(VoucherDefinition.SObjectType) });

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherDefinitionByIds(null);
    }
    @isTest
    static void selectVoucherDefinitionByName(){
        VoucherSelector.selectVoucherDefinitionByName('');

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherDefinitionByName('');
    }
    @isTest
    static void selectVoucherDefinitionByCodePrefix(){
        VoucherSelector.selectVoucherDefinitionByCodePrefix('');

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherDefinitionByCodePrefix('');
    }
    @isTest
    static void countIssuedByDefinitionId(){
        VoucherSelector.countIssuedByDefinitionId(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.countIssuedByDefinitionId(null);
    }
    @isTest
    static void selectByMemberIdsAndDefinitionCodePrefixes(){
        VoucherSelector.selectByMemberIdsAndDefinitionCodePrefixes(null, null);
        // Non-empty set exercises the query branch (past the null/empty guard).
        VoucherSelector.selectByMemberIdsAndDefinitionCodePrefixes(
            new Set<Id>{ generateFakeId(LoyaltyProgramMember.SObjectType) },
            new Set<String>{ 'TEST-' }
        );

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectByMemberIdsAndDefinitionCodePrefixes(null, null);
    }
    @isTest
    static void selectVoucherById(){
        VoucherSelector.selectVoucherById(null);

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVoucherById(null);
    }
    @isTest
    static void selectVouchersForExpiration(){
        VoucherSelector.selectVouchersForExpiration();

        VoucherSelector.setInstance(new VoucherSelectorMock());
        VoucherSelector.selectVouchersForExpiration();
    }
}
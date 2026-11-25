/**
 * Description:
 * Test class for EnrollmentUtils to validate the end-to-end enrollment workflow.
 * Tests cover account cloning, loyalty program member creation, child record creation,
 * and reservation reparenting.
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-04-16: DigitalAlchemy
 *   Created comprehensive test class with @TestSetup method for EnrollmentUtils.
 * - 2026-06-30: DigitalAlchemy
 *   Added tests for 8-arg processMemberEnrollment and 6-arg createLoyaltyProgramMember overloads
 *   (PMS tracking fields), PMS-variant source pending status, and 'PMS - China' GuestPMSId creation.
 * - 2026-07-14: DigitalAlchemy
 *   testUpdateExistingAccountRecord updated for the 3-arg updateExistingAccountRecord: asserts the
 *   note names the actual channel instead of the hardcoded 'PMS Enrollment process' wording.
 * - 2026-07-15: DigitalAlchemy
 *   Registration source-type tracking per BG: PMS_Enrol_Method__c assertions re-pointed at the
 *   generic Enroll_Method__c (payload enrolMethod honoured only for 'PMS - China', Email default
 *   otherwise); new tests for deriveRegisterSourceType and deriveEnrollMethod.
 * - 2026-07-20: DigitalAlchemy
 *   RegisterSource__c now collapses 'PMS - China' to 'PMS' (RegisterSourceType__c keeps the
 *   region distinction) — testProcessMemberEnrollment_EightArg_PMSTrackingFields updated,
 *   new testDeriveRegisterSource_CollapsesPMSChinaOnly test added.
 * - 2026-08-13: DigitalAlchemy
 *   Added coverage for the dangling ReservationMasterData__c lookup guard
 *   (EnrollmentUtils.clearDanglingReservationMasterDataLookups): real end-to-end DML proof that
 *   a dangling RoomType__c no longer blocks the reparenting update, a valid RoomType__c is never
 *   touched, and unit-level per-field/bulk coverage for RoomType__c/RateType__c/PaymentMethod__c
 *   together. ReservationSelectorMock gained selectExistingReservationMasterDataIds +
 *   existingMasterDataIdsToReturn.
 * - 2026-08-14: DigitalAlchemy
 *   New tests for the Member Portal unresolved-property fallback: a real Hotel_Id__c still
 *   resolves to RegisterProperty__c, an unresolved one lands RegisterSource__c = 'Event' /
 *   RegisterSourceType__c = the raw value instead of throwing, and non-Member-Portal channels
 *   (PMS) keep the original throw-on-invalid-hotelId behavior unchanged.
 * - 2026-08-24: DigitalAlchemy
 *   New tests for the isMemberPortalChannel overload: an enrollmentSource that is NOT the literal
 *   'Member Portal' (e.g. 'email', what the login page actually sends) still gets the safe
 *   unresolved-property fallback when isMemberPortalChannel = true is passed explicitly, and a
 *   non-Member-Portal caller that doesn't pass the flag is unaffected and still throws.
 */
@isTest
public class EnrollmentUtilsTest {

    // Mock classes for Selectors
    public class LoyaltyMembershipSelectorMock implements LoyaltyMembershipSelector.ILoyaltyMembershipSelector {
        public LoyaltyProgram programToReturn;
        
        public LoyaltyMembershipSelectorMock() {
            // Query the real loyalty program created in @TestSetup
            List<LoyaltyProgram> programs = [SELECT Id, Name FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];
            if (!programs.isEmpty()) {
                this.programToReturn = programs[0];
            } else {
                // Fallback to creating a program object (though this shouldn't happen in tests)
                this.programToReturn = new LoyaltyProgram();
                this.programToReturn.Id = generateFakeId(LoyaltyProgram.SObjectType);
                this.programToReturn.Name = 'withBanyan';
            }
        }
        
        public LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId) { return null; }
        public LoyaltyProgramMember selectLoyaltyProgramMember(Id contactId) { return null; }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByIds(Set<Id> memberIds) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds) { return new List<LoyaltyProgramMember>(); }
        public LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId) { return null; }
        public LoyaltyMemberTier selectLoyaltyMemberTier(Id loyaltyMemberId) { return null; }
        
        public LoyaltyProgram selectLoyaltyProgram(String programName) {
            return this.programToReturn;
        }
        
        public List<LoyaltyProgramMember> selectReservationMember(String firstName, String lastName, String email) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByName(String firstName, String lastName) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByEmail(String email) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByPhone(String phone) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberByMemberId(String memberId) { return new List<LoyaltyProgramMember>(); }
        public List<LoyaltyProgramMember> selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate) { return new List<LoyaltyProgramMember>(); }
        public List<AggregateResult> countNumberOfEnrolByProperty(String propertyId, Date sinceDate) { return new List<AggregateResult>(); }
        public List<AggregateResult> getEnrollmentByPropertyMTD(Integer limitNumber) { return new List<AggregateResult>(); }
        public List<Voucher> selectVoucherByAccountId(Id accountId) { return new List<Voucher>(); }
        public List<Voucher> selectAvailableVoucherByAccountId(Id accountId) { return new List<Voucher>(); }
        public List<Voucher> searchVoucherByVoucherNumber(String voucherNumber) { return new List<Voucher>(); }
        public List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames) { return new List<VoucherDefinition>(); }
        public List<LoyaltyTier> selectLoyaltyTierWithBANYAN() { return new List<LoyaltyTier>(); }
        public List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds) { return new List<LoyaltyTier>(); }
        public List<MemberBenefit> selectMemberBenefit(Id accountId) { return new List<MemberBenefit>(); }
        public List<LoyaltyTierBenefit> selectAllTierBenefit() { return new List<LoyaltyTierBenefit>(); }
        public List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds) { return new List<LoyaltyTierBenefit>(); }
        public List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds) { return new List<BenefitFacility__c>(); }
        public Integer getLatestMembershipNumber() { return 1; }
        public Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds) { return new Map<Id, LoyaltyMemberTier>(); }
        public List<LoyaltyMemberTier> selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds) { return new List<LoyaltyMemberTier>(); }
        public List<JournalType> selectJournalType(Set<String> journalTypes) { return new List<JournalType>(); }
        public List<JournalSubType> selectJournalSubType(Set<String> journalSubTypes) { return new List<JournalSubType>(); }
        public Database.QueryLocator selectMembersWithExpiredVisaBenefits() { return Database.getQueryLocator([SELECT Id FROM LoyaltyProgramMember WHERE Id = null]); }
    }

    public class ReservationSelectorMock implements ReservationSelector.IReservationSelector {
        public List<Reservation__c> reservationsToReturn = new List<Reservation__c>();
        // Ids this mock reports as still-existing ReservationMasterData__c records — used by the
        // dangling-lookup-clearing tests below. Defaults to "everything referenced is dangling"
        // (empty set); tests that need a value to survive add it explicitly.
        public Set<Id> existingMasterDataIdsToReturn = new Set<Id>();

        public List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId) {
            return this.reservationsToReturn;
        }

        public List<Reservation__c> selectReservationByAccountId(Id accountId) { return new List<Reservation__c>(); }
        public Reservation__c selectReservationByCombinedKey(String combinedKey) { return null; }
        public List<Reservation__c> selectReservationToday() { return new List<Reservation__c>(); }
        public List<Reservation__c> selectMemberReservationToday() { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountId(Id accountId) { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId, String excludeKey) { return new List<Reservation__c>(); }
        public List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds, Date startFromDate) { return new List<Reservation__c>(); }
        public Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds) { return new Map<Id, List<Reservation__c>>(); }
        public List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys) { return new List<ReservationMasterData__c>(); }
        public List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate) { return new List<Reservation__c>(); }
        public List<EmailOTA__c> selectAllOTADomain() { return new List<EmailOTA__c>(); }
        public Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids) { return existingMasterDataIdsToReturn; }
    }

    // Helper method to generate fake Ids for testing
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    /**
     * @TestSetup method called initializeData to create dummy records for tests
     */
    @TestSetup
    static void initializeData() {
        // Create Loyalty Program
        LoyaltyProgram program = new LoyaltyProgram(
            Name = 'withBanyan'
        );
        insert program;

        // Create Property
        Property__c property = new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'HOTEL001',
            PMSInstance__c = 'INSTANCE1',
            PMSHotelId__c = 'HOTEL001'
        );
        insert property;

        // Create test Person Account
        Account testAccount = new Account(
            FirstName = 'John',
            LastName = 'Doe',
            PersonEmail = 'john.doe@example.com',
            PersonMobilePhone = '+1234567890',
            Guest_Id_PMS__c = 'GUEST001',
            Description = 'Original test account'
        );
        insert testAccount;

        // Create test Reservations linked to the account
        List<Reservation__c> reservations = new List<Reservation__c>();
        for (Integer i = 0; i < 3; i++) {
            reservations.add(new Reservation__c(
                Guest__c = testAccount.Id,
                Property__c = property.Id,
                Arrival_Date__c = Date.today().addDays(i),
                Departure_Date__c = Date.today().addDays(i + 2),
                Reservation_Status__c = 'Confirmed',
                Member_Reservation_Qualifications__c = false,
                combinedKey__c='HOTEL1_RES123'+i
            ));
        }
        insert reservations;
    }

    @isTest
    static void testProcessMemberEnrollment_PMSSource_WithExistingAccount() {
        // Setup test data
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Guest_Id_PMS__c, Description FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        ReservationSelectorMock reservationMock = new ReservationSelectorMock();
        List<Reservation__c> existingReservations = [SELECT Id, Guest__c, RoomType__c, RateType__c, PaymentMethod__c FROM Reservation__c WHERE Guest__c = :existingAccount.Id];
        reservationMock.reservationsToReturn = existingReservations;
        ReservationSelector.setInstance(reservationMock);

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            existingAccount,
            'PMS',
            property.Hotel_Id__c,
            'GUEST001'
        );
        Test.stopTest();

        // Verify LoyaltyProgramMember was created
        System.assertNotEquals(null, member, 'LoyaltyProgramMember should be created');
        System.assertNotEquals(null, member.Id, 'LoyaltyProgramMember should have an Id');
        System.assertEquals('PMS', member.RegisterSource__c, 'RegisterSource should be PMS');

        // Verify new Account was created (cloned)
        List<Account> accounts = [SELECT Id, FirstName, LastName, PersonEmail, Description, Original_Email__c FROM Account];
        System.assertEquals(2, accounts.size(), 'Should have 2 accounts (original + cloned)');

        // Verify original account was updated
        Account originalAccount = [SELECT Id, PersonEmail, Original_Email__c, Description FROM Account WHERE Id = :existingAccount.Id];
        System.assertEquals(null, originalAccount.PersonEmail, 'PersonEmail should be cleared on original account');
        System.assertEquals('john.doe@example.com', originalAccount.Original_Email__c, 'Original email should be preserved');
        System.assert(originalAccount.Description.contains('Cloned to'), 'Description should contain clone reference');

        // Verify GuestPMSId__c was created
        List<GuestPMSId__c> pmsIds = [SELECT Id, Account__c, ParentId__c, ChildId__c FROM GuestPMSId__c];
        System.assertEquals(1, pmsIds.size(), 'Should have 1 GuestPMSId__c record');
        System.assertEquals('HOTEL001_GUEST001', pmsIds[0].ParentId__c, 'ParentId should match expected value');

        // Verify ContactPointEmail was created
        List<ContactPointEmail> emails = [SELECT Id, EmailAddress FROM ContactPointEmail];
        System.assertEquals(1, emails.size(), 'Should have 1 ContactPointEmail record');
        System.assertEquals('john.doe@example.com', emails[0].EmailAddress, 'Email should match');

        // Verify ContactPointPhone was created
        List<ContactPointPhone> phones = [SELECT Id, TelephoneNumber FROM ContactPointPhone];
        System.assertEquals(1, phones.size(), 'Should have 1 ContactPointPhone record');
        System.assertEquals('+1234567890', phones[0].TelephoneNumber, 'Phone should match');

        // Verify reservations were reparented
        List<Reservation__c> updatedReservations = [SELECT Id, Guest__c, Member_Reservation_Qualifications__c FROM Reservation__c WHERE Guest__c != :existingAccount.Id];
        System.assertEquals(3, updatedReservations.size(), 'All reservations should be reparented');
        for (Reservation__c res : updatedReservations) {
            System.assertEquals(true, res.Member_Reservation_Qualifications__c, 'Member_Reservation_Qualifications__c should be set to true');
        }
    }

    @isTest
    static void testProcessMemberEnrollment_EmployeePortalSource() {
        // Setup test data
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Guest_Id_PMS__c, Description FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            existingAccount,
            'Employee Portal',
            property.Hotel_Id__c,
            null
        );
        Test.stopTest();

        // Verify LoyaltyProgramMember was created with Pending status
        System.assertNotEquals(null, member, 'LoyaltyProgramMember should be created');
        System.assertEquals('Employee Portal', member.RegisterSource__c, 'RegisterSource should be Employee Portal');
        System.assertNotEquals('Active', member.MemberStatus, 'MemberStatus should not be Active for Employee Portal');
    }

    // Partner source (Visa batch, since 2026-07-10) must keep MemberStatus = Pending
    // Activation so the MC activation journey can run after enrollment.
    @isTest
    static void testProcessMemberEnrollment_PartnerSource_StaysPending() {
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Guest_Id_PMS__c, Description FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            existingAccount,
            'Partner',
            null,
            null
        );
        Test.stopTest();

        Assert.isNotNull(member, 'LoyaltyProgramMember should be created');
        Assert.areEqual('Partner', member.RegisterSource__c, 'RegisterSource should be Partner');
        Assert.areNotEqual('Active', member.MemberStatus, 'Partner enrollments must stay Pending Activation');
    }

    @isTest
    static void testProcessMemberEnrollment_MemberPortalSource() {
        // Setup test data
        Account newAccount = new Account(
            FirstName = 'Jane',
            LastName = 'Smith',
            PersonEmail = 'jane.smith@example.com',
            PersonMobilePhone = '+9876543210',
            Description = ''
        );
        insert newAccount;
        newAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account WHERE Id = :newAccount.Id];

        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            newAccount,
            'Member Portal',
            property.Hotel_Id__c,
            null
        );
        Test.stopTest();

        // Verify LoyaltyProgramMember was created with Active status
        System.assertNotEquals(null, member, 'LoyaltyProgramMember should be created');
        System.assertEquals('Member Portal', member.RegisterSource__c, 'RegisterSource should be Member Portal');
        System.assertEquals('Active', member.MemberStatus, 'MemberStatus should be Active for Member Portal');

        // Verify no GuestPMSId__c was created (not PMS source)
        List<GuestPMSId__c> pmsIds = [SELECT Id FROM GuestPMSId__c WHERE Account__r.PersonEmail = 'jane.smith@example.com'];
        System.assertEquals(0, pmsIds.size(), 'Should not create GuestPMSId__c for non-PMS enrollment');
    }

    @isTest
    static void testCreateNewAccountRecord_WithExistingAccount() {
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, Description FROM Account LIMIT 1];

        Test.startTest();
        Account newAccount = EnrollmentUtils.createNewAccountRecord(existingAccount, 'PMS');
        Test.stopTest();

        System.assertNotEquals(null, newAccount.Id, 'New account should have an Id');
        System.assertNotEquals(existingAccount.Id, newAccount.Id, 'New account should have different Id from original');
        System.assert(newAccount.Description.contains('Cloned from'), 'Description should indicate cloning');
        System.assert(newAccount.Description.contains('PMS Enrollment'), 'Description should mention enrollment source');
    }

    @isTest
    static void testCreateNewAccountRecord_NewAccount() {
        Account newAccountData = new Account(
            FirstName = 'New',
            LastName = 'User',
            PersonEmail = 'new.user@example.com'
        );

        Test.startTest();
        Account createdAccount = EnrollmentUtils.createNewAccountRecord(newAccountData, 'Member Portal');
        Test.stopTest();

        System.assertNotEquals(null, createdAccount.Id, 'Account should be created');
        System.assert(createdAccount.Description.contains('no existing account was found'), 'Description should indicate new account');
        System.assert(createdAccount.Description.contains('Member Portal'), 'Description should mention enrollment source');
    }

    @isTest
    static void testUpdateExistingAccountRecord() {
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, Description FROM Account LIMIT 1];
        Account newAccount = new Account(
            FirstName = 'Clone',
            LastName = 'Account',
            PersonEmail = 'clone@example.com'
        );
        insert newAccount;

        Test.startTest();
        Account updatedAccount = EnrollmentUtils.updateExistingAccountRecord(existingAccount, newAccount, 'Member Portal');
        Test.stopTest();

        Assert.areEqual('john.doe@example.com', updatedAccount.Original_Email__c, 'Original email should be preserved');
        Assert.isNull(updatedAccount.PersonEmail, 'PersonEmail should be cleared');
        Assert.isTrue(updatedAccount.Description.contains('Cloned to'), 'Description should reference new account');
        Assert.isTrue(updatedAccount.Description.contains('PersonEmail is removed'), 'Description should explain email removal');
        // 2026-07-14: the note must name the ACTUAL channel, not the hardcoded 'PMS' wording.
        Assert.isTrue(updatedAccount.Description.contains('Member Portal Enrollment process'), 'Description should name the actual enrollment channel');
        Assert.isFalse(updatedAccount.Description.contains('PMS Enrollment process'), 'Hardcoded PMS wording must be gone for non-PMS channels');
    }

    @isTest
    static void testCreateGuestPMSId() {
        Account testAccount = [SELECT Id FROM Account LIMIT 1];
        String hotelId = 'HOTEL001';
        String guestPMSID = 'GUEST123';

        Test.startTest();
        GuestPMSId__c pmsId = EnrollmentUtils.createGuestPMSId(testAccount, hotelId, guestPMSID);
        Test.stopTest();

        System.assertEquals(testAccount.Id, pmsId.Account__c, 'Account should be linked');
        System.assertEquals('HOTEL001_GUEST123', pmsId.ParentId__c, 'ParentId should match expected format');
        System.assertEquals('HOTEL001_GUEST123', pmsId.ChildId__c, 'ChildId should match expected format');
        System.assertEquals(true, pmsId.isPrimary__c, 'Should be marked as primary');
    }

    @isTest
    static void testCreateContactPointEmail() {
        Account testAccount = [SELECT Id, PersonEmail FROM Account LIMIT 1];

        Test.startTest();
        ContactPointEmail cpe = EnrollmentUtils.createContactPointEmail(testAccount);
        Test.stopTest();

        System.assertEquals(testAccount.Id, cpe.ParentId, 'ParentId should be account Id');
        System.assertEquals(testAccount.PersonEmail, cpe.EmailAddress, 'EmailAddress should match');
        System.assert(cpe.UniqueKey__c.contains(testAccount.Id), 'UniqueKey should contain account Id');
        System.assert(cpe.UniqueKey__c.contains(testAccount.PersonEmail), 'UniqueKey should contain email');
    }

    @isTest
    static void testCreateContactPointPhone() {
        Account testAccount = [SELECT Id, PersonMobilePhone FROM Account LIMIT 1];

        Test.startTest();
        ContactPointPhone cpp = EnrollmentUtils.createContactPointPhone(testAccount);
        Test.stopTest();

        System.assertEquals(testAccount.Id, cpp.ParentId, 'ParentId should be account Id');
        System.assertEquals(testAccount.PersonMobilePhone, cpp.TelephoneNumber, 'TelephoneNumber should match');
        System.assert(cpp.UniqueKey__c.contains(testAccount.Id), 'UniqueKey should contain account Id');
        System.assert(cpp.UniqueKey__c.contains(testAccount.PersonMobilePhone), 'UniqueKey should contain phone');
    }

    @isTest
    static void testUpdateRelatedReservationRecordsWithNewAccountId() {
        Account oldAccount = [SELECT Id FROM Account LIMIT 1];
        Account newAccount = new Account(
            FirstName = 'New',
            LastName = 'Member',
            PersonEmail = 'new.member@example.com'
        );
        insert newAccount;

        // Setup mock to return reservations
        ReservationSelectorMock reservationMock = new ReservationSelectorMock();
        List<Reservation__c> existingReservations = [SELECT Id, Guest__c, Member_Reservation_Qualifications__c, RoomType__c, RateType__c, PaymentMethod__c FROM Reservation__c WHERE Guest__c = :oldAccount.Id];
        reservationMock.reservationsToReturn = existingReservations;
        ReservationSelector.setInstance(reservationMock);

        Test.startTest();
        EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId(oldAccount.Id, newAccount.Id);
        Test.stopTest();

        // Verify all reservations were updated to point to new account
        List<Reservation__c> updatedReservations = [SELECT Id, Guest__c, Member_Reservation_Qualifications__c FROM Reservation__c WHERE Guest__c = :newAccount.Id];
        System.assertEquals(3, updatedReservations.size(), 'All 3 reservations should be reparented');
        
        for (Reservation__c res : updatedReservations) {
            System.assertEquals(newAccount.Id, res.Guest__c, 'Reservation should point to new account');
            System.assertEquals(true, res.Member_Reservation_Qualifications__c, 'Member_Reservation_Qualifications__c should be true');
        }

        // Verify no reservations remain with old account
        List<Reservation__c> oldReservations = [SELECT Id FROM Reservation__c WHERE Guest__c = :oldAccount.Id];
        System.assertEquals(0, oldReservations.size(), 'No reservations should remain with old account');
    }

    // Reproduces the real PROD failure (docs/rca/reservation-dangling-master-data-lookup-rca.md):
    // a reservation with a dangling RoomType__c used to fail Salesforce's lookup-filter
    // revalidation on this exact reparenting update, throwing FIELD_FILTER_VALIDATION_EXCEPTION
    // and aborting the whole enrollment. This is real DML against a real inserted record — the
    // dangling Id is set in memory (never persisted with that value, since the filter would
    // reject it at insert time too) and only cleared by the method under test just before the
    // real save, so this proves the fix against actual platform enforcement, not mocked behavior.
    @isTest
    static void testUpdateRelatedReservationRecordsWithNewAccountId_ClearsDanglingRoomType() {
        Account oldAccount = [SELECT Id FROM Account LIMIT 1];
        Account newAccount = new Account(
            FirstName = 'New',
            LastName = 'Member',
            PersonEmail = 'new.member.dangling@example.com'
        );
        insert newAccount;

        Reservation__c reservation = [SELECT Id, Guest__c, RoomType__c, RateType__c, PaymentMethod__c FROM Reservation__c WHERE Guest__c = :oldAccount.Id LIMIT 1];
        reservation.RoomType__c = 'a0X000000000000AAA'; // fabricated, never a real ReservationMasterData__c Id

        ReservationSelectorMock reservationMock = new ReservationSelectorMock();
        reservationMock.reservationsToReturn = new List<Reservation__c>{ reservation };
        // existingMasterDataIdsToReturn stays empty — nothing referenced resolves, so the
        // fabricated RoomType__c must be treated as dangling.
        ReservationSelector.setInstance(reservationMock);

        Test.startTest();
        EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId(oldAccount.Id, newAccount.Id);
        Test.stopTest();

        Reservation__c reloaded = [SELECT Guest__c, RoomType__c, Member_Reservation_Qualifications__c FROM Reservation__c WHERE Id = :reservation.Id];
        Assert.areEqual(newAccount.Id, reloaded.Guest__c, 'Reparenting must still happen even though RoomType__c was dangling');
        Assert.isNull(reloaded.RoomType__c, 'The dangling RoomType__c must be cleared, not left pointing at a non-existent record');
        Assert.isTrue(reloaded.Member_Reservation_Qualifications__c, 'Member_Reservation_Qualifications__c must still be stamped true');
    }

    // A RoomType__c that still resolves to a real ReservationMasterData__c record must never be
    // touched, even though it is being reparented to a new Account in the same transaction.
    @isTest
    static void testUpdateRelatedReservationRecordsWithNewAccountId_PreservesValidRoomType() {
        ReservationMasterData__c validRoomType = new ReservationMasterData__c(
            FieldName__c = 'RoomType',
            ExternalKey__c = 'ROOMTYPE-VALID-' + Datetime.now().getTime(),
            Description__c = 'Deluxe Room'
        );
        insert validRoomType;

        Account oldAccount = [SELECT Id FROM Account LIMIT 1];
        Account newAccount = new Account(
            FirstName = 'New',
            LastName = 'Member',
            PersonEmail = 'new.member.validroomtype@example.com'
        );
        insert newAccount;

        Reservation__c reservation = [SELECT Id, Guest__c, RoomType__c, RateType__c, PaymentMethod__c FROM Reservation__c WHERE Guest__c = :oldAccount.Id LIMIT 1];
        reservation.RoomType__c = validRoomType.Id;
        update reservation;

        ReservationSelectorMock reservationMock = new ReservationSelectorMock();
        reservationMock.reservationsToReturn = new List<Reservation__c>{
            [SELECT Id, Guest__c, RoomType__c, RateType__c, PaymentMethod__c FROM Reservation__c WHERE Id = :reservation.Id]
        };
        reservationMock.existingMasterDataIdsToReturn = new Set<Id>{ validRoomType.Id };
        ReservationSelector.setInstance(reservationMock);

        Test.startTest();
        EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId(oldAccount.Id, newAccount.Id);
        Test.stopTest();

        Reservation__c reloaded = [SELECT Guest__c, RoomType__c FROM Reservation__c WHERE Id = :reservation.Id];
        Assert.areEqual(newAccount.Id, reloaded.Guest__c, 'Reparenting must still happen');
        Assert.areEqual(validRoomType.Id, reloaded.RoomType__c, 'A RoomType__c that still resolves must never be cleared');
    }

    // Unit-level coverage of the helper itself: blank, valid, and dangling values for all three
    // ReservationMasterData__c lookup fields (RoomType__c/RateType__c/PaymentMethod__c), in a
    // single bulk call — proving the fix is per-field (a dangling RoomType__c does not affect an
    // untouched RateType__c on the same row) and bulk-safe (one existence-check query covers
    // every reservation in the batch, not one query per record).
    @isTest
    static void testClearDanglingReservationMasterDataLookups_MixedFieldsAndRecords() {
        ReservationMasterData__c validMaster = new ReservationMasterData__c(
            FieldName__c = 'RoomType',
            ExternalKey__c = 'ROOMTYPE-MIXED-' + Datetime.now().getTime(),
            Description__c = 'Suite'
        );
        insert validMaster;
        Id danglingId = 'a0X000000000000BBB';

        Reservation__c blankFields = new Reservation__c(combinedKey__c = 'MIXED-BLANK');
        Reservation__c allValid = new Reservation__c(
            combinedKey__c = 'MIXED-VALID',
            RoomType__c = validMaster.Id,
            RateType__c = validMaster.Id,
            PaymentMethod__c = validMaster.Id
        );
        Reservation__c allDangling = new Reservation__c(
            combinedKey__c = 'MIXED-DANGLING',
            RoomType__c = danglingId,
            RateType__c = danglingId,
            PaymentMethod__c = danglingId
        );
        Reservation__c oneDanglingOneValid = new Reservation__c(
            combinedKey__c = 'MIXED-PARTIAL',
            RoomType__c = danglingId,
            RateType__c = validMaster.Id
        );
        List<Reservation__c> reservations = new List<Reservation__c>{ blankFields, allValid, allDangling, oneDanglingOneValid };

        Test.startTest();
        EnrollmentUtils.clearDanglingReservationMasterDataLookups(reservations);
        Test.stopTest();

        Assert.isNull(blankFields.RoomType__c, 'A field that was already blank must stay blank');

        Assert.areEqual(validMaster.Id, allValid.RoomType__c, 'A resolving RoomType__c must not be cleared');
        Assert.areEqual(validMaster.Id, allValid.RateType__c, 'A resolving RateType__c must not be cleared');
        Assert.areEqual(validMaster.Id, allValid.PaymentMethod__c, 'A resolving PaymentMethod__c must not be cleared');

        Assert.isNull(allDangling.RoomType__c, 'A dangling RoomType__c must be cleared');
        Assert.isNull(allDangling.RateType__c, 'A dangling RateType__c must be cleared');
        Assert.isNull(allDangling.PaymentMethod__c, 'A dangling PaymentMethod__c must be cleared');

        Assert.isNull(oneDanglingOneValid.RoomType__c, 'The dangling field on a mixed record must still be cleared');
        Assert.areEqual(validMaster.Id, oneDanglingOneValid.RateType__c, 'The resolving field on the same mixed record must be untouched');
    }

    @isTest
    static void testCreateLoyaltyProgramMember() {
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        // Setup mock
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(testAccount, 'PMS', property.Hotel_Id__c);
        Test.stopTest();

        System.assertNotEquals(null, member.Id, 'LoyaltyProgramMember should be created');
        System.assertEquals('PMS', member.RegisterSource__c, 'RegisterSource should be PMS');
        System.assertNotEquals('Active', member.MemberStatus, 'MemberStatus should not be Active for PMS source');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_MemberPortal_PropertyResolved() {
        // A real Hotel_Id__c still resolves to RegisterProperty__c for Member Portal, via the
        // PropertySelector query path rather than the external-Id upsert used by other channels.
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(
            testAccount, 'Member Portal', property.Hotel_Id__c
        );
        Test.stopTest();

        Assert.areEqual(property.Id, member.RegisterProperty__c, 'RegisterProperty should resolve to the matching Property__c');
        Assert.areEqual('Member Portal', member.RegisterSource__c, 'RegisterSource should stay Member Portal when the property resolves');
        Assert.isNull(member.RegisterSourceType__c, 'RegisterSourceType should be blank for a resolved Member Portal enrollment');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_MemberPortal_PropertyUnresolved() {
        // An unrecognized RegisterProperty__c code (e.g. a guest-typed event kiosk code) must not
        // crash enrollment with the external-Id INVALID_FIELD error — it should fall back to an
        // Event-sourced member and preserve the raw value for traceability.
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(
            testAccount, 'Member Portal', 'manduka'
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should still be created despite the unresolved property code');
        Assert.isNull(member.RegisterProperty__c, 'RegisterProperty should stay unset when the code does not resolve');
        Assert.areEqual('Event', member.RegisterSource__c, 'RegisterSource should fall back to Event');
        Assert.areEqual('manduka', member.RegisterSourceType__c, 'RegisterSourceType should carry the raw unresolved value');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_PMS_InvalidHotelId_StillThrows() {
        // Non-Member-Portal channels (PMS, Employee Portal, VISA) keep the original external-Id
        // upsert behavior — an invalid hotelId still throws rather than silently falling back.
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        try {
            EnrollmentUtils.createLoyaltyProgramMember(testAccount, 'PMS', 'manduka');
            Assert.fail('An invalid hotelId on a non-Member-Portal source should still throw');
        } catch (AccountUtils.CustomException ex) {
            Assert.isTrue(
                ex.getMessage().contains('createLoyaltyProgramMember'),
                'Exception should be the wrapped createLoyaltyProgramMember failure'
            );
        }
        Test.stopTest();
    }

    @isTest
    static void testCreateLoyaltyProgramMember_NonLiteralSource_ExplicitChannelFlag_DoesNotThrow() {
        // Reproduces the live PROD gap: the Member Portal login page sends RegisterSource__c =
        // 'email', not the literal 'Member Portal' string this method used to gate on, so an
        // unresolved property code (e.g. 'CRO') threw INVALID_FIELD even after the 2026-08-14 fix.
        // isMemberPortalChannel = true must force the safe fallback regardless of enrollmentSource.
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(
            testAccount, 'email', 'CRO', null, null, null, true
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should still be created despite the unresolved property code');
        Assert.isNull(member.RegisterProperty__c, 'RegisterProperty should stay unset when the code does not resolve');
        Assert.areEqual('Event', member.RegisterSource__c, 'RegisterSource should fall back to Event, not the raw email value');
        Assert.areEqual('CRO', member.RegisterSourceType__c, 'RegisterSourceType should carry the raw unresolved value');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_NonLiteralSource_NoChannelFlag_StillThrows() {
        // Control case: without the explicit flag, a non-'Member Portal' source keeps the original
        // throw-on-invalid-hotelId behavior — confirms the flag is additive, not a broadened default.
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        try {
            EnrollmentUtils.createLoyaltyProgramMember(testAccount, 'email', 'CRO');
            Assert.fail('An invalid hotelId without the Member Portal channel flag should still throw');
        } catch (AccountUtils.CustomException ex) {
            Assert.isTrue(
                ex.getMessage().contains('createLoyaltyProgramMember'),
                'Exception should be the wrapped createLoyaltyProgramMember failure'
            );
        }
        Test.stopTest();
    }

    @isTest
    static void testProcessMemberEnrollment_MemberPortalChannelFlag_UnresolvedProperty_DoesNotThrow() {
        // Same gap, exercised through the processMemberEnrollment overload MemberPortalRegistrationHandler
        // actually calls, with a fresh (uncloned) Account — end-to-end through the 5-arg Boolean overload.
        Account newAccount = new Account(
            FirstName = 'New',
            LastName = 'Guest',
            PersonEmail = 'new.guest.cro@example.com',
            Description = ''
        );
        insert newAccount;
        newAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account WHERE Id = :newAccount.Id];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            newAccount, 'email', 'CRO', null, true
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should still be created despite the unresolved property code');
        Assert.areEqual('Event', member.RegisterSource__c, 'RegisterSource should fall back to Event, not the raw email value');
        Assert.areEqual('CRO', member.RegisterSourceType__c, 'RegisterSourceType should carry the raw unresolved value');
    }

    @isTest
    static void testUpdateNewAccountRecord() {
        Account testAccount = [SELECT Id, PersonContactId FROM Account LIMIT 1];
        LoyaltyProgram program = [SELECT Id FROM LoyaltyProgram WHERE Name = 'withBanyan' LIMIT 1];

        // Create a loyalty program member
        LoyaltyProgramMember member = new LoyaltyProgramMember(
            ProgramId = program.Id,
            ContactId = testAccount.PersonContactId,
            MembershipNumber = 'WB260001',
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;

        Test.startTest();
        Account updatedAccount = EnrollmentUtils.updateNewAccountRecord(testAccount, member);
        Test.stopTest();

        System.assertEquals(member.MembershipNumber, updatedAccount.WithBanyanMembershipNumber__c, 'Membership number should be set');
        System.assertEquals(member.Id, updatedAccount.withBanyanMembership__pc, 'Membership Id should be linked');
    }

    @isTest
    static void testProcessMemberEnrollment_WithoutEmailAndPhone() {
        // Create account without email and phone
        Account accountWithoutContact = new Account(
            FirstName = 'NoContact',
            LastName = 'User',
            Description = ''
        );
        insert accountWithoutContact;
        accountWithoutContact = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account WHERE Id = :accountWithoutContact.Id];

        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        // Setup mocks
        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            accountWithoutContact,
            'Member Portal',
            property.Hotel_Id__c,
            null
        );
        Test.stopTest();

        // Verify member was created
        System.assertNotEquals(null, member, 'LoyaltyProgramMember should be created');

        // Verify no ContactPointEmail or ContactPointPhone were created
        List<Account> accts = [SELECT Id, PersonContactId FROM Account WHERE Id = :accountWithoutContact.Id];
        Id contactId = accts[0].PersonContactId;
        
        List<ContactPointEmail> emails = [SELECT Id FROM ContactPointEmail WHERE ParentId = :accountWithoutContact.Id];
        System.assertEquals(0, emails.size(), 'Should not create ContactPointEmail when no email provided');

        List<ContactPointPhone> phones = [SELECT Id FROM ContactPointPhone WHERE ParentId = :accountWithoutContact.Id];
        System.assertEquals(0, phones.size(), 'Should not create ContactPointPhone when no phone provided');
    }

    @isTest
    static void testProcessMemberEnrollment_EightArg_PMSTrackingFields() {
        // Verifies the 8-arg overload stores PMS tracking fields on the LPM.
        Account account = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            account,
            'PMS - China',
            property.Hotel_Id__c,
            'GUEST001',
            '{"raw":"body"}',
            'RHOTEL001',
            'pms_operator_01',
            'Mobile'
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created');
        // RegisterSource__c collapses 'PMS - China' to the generic 'PMS' (2026-07-20 per BG) —
        // RegisterSourceType__c is the field that keeps the China/NonChina distinction.
        Assert.areEqual('PMS',            member.RegisterSource__c,          'RegisterSource__c should collapse PMS - China to PMS');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_CHINA, member.RegisterSourceType__c,
            'RegisterSourceType__c should be derived as PMS - China');
        Assert.areEqual('RHOTEL001',      member.PMS_Registered_Hotel_ID__c, 'PMS_Registered_Hotel_ID__c should be stored');
        Assert.areEqual('pms_operator_01',member.Enrolled_By_PMS_User__c,   'Enrolled_By_PMS_User__c should be stored');
        // PMS - China is the ONLY source that honours the payload enrolMethod (2026-07-15 per BG)
        Assert.areEqual('Mobile',         member.Enroll_Method__c,           'Enroll_Method__c should store the payload enrolMethod for PMS - China');
        // PMS - China starts with PMS so status must remain Pending, not Active
        Assert.areNotEqual('Active', member.MemberStatus, 'MemberStatus should stay Pending for PMS variant source');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_SixArg_PMSTrackingFields() {
        // Verifies the 6-arg overload sets PMS tracking fields in a single upsert.
        Account account = [SELECT Id, PersonContactId FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(
            account,
            'PMS',
            property.Hotel_Id__c,
            'RHOTEL001',
            'pms_user_99',
            'Email'
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created');
        Assert.areEqual('RHOTEL001',  member.PMS_Registered_Hotel_ID__c, 'PMS_Registered_Hotel_ID__c should be set');
        Assert.areEqual('pms_user_99',member.Enrolled_By_PMS_User__c,   'Enrolled_By_PMS_User__c should be set');
        // Non-China source: payload enrolMethod is ignored, Email default applies (2026-07-15 per BG)
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT, member.Enroll_Method__c,
            'Enroll_Method__c should default to Email for non-China sources');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_NONCHINA, member.RegisterSourceType__c,
            'RegisterSourceType__c should be derived as PMS - NonChina for a PMS-prefixed non-China source');
    }

    // ─── deriveRegisterSource (2026-07-20, per BG) ──

    @isTest
    static void testDeriveRegisterSource_CollapsesPMSChinaOnly() {
        Assert.areEqual('PMS', EnrollmentUtils.deriveRegisterSource('PMS - China'),
            'PMS - China collapses to the generic PMS');
        Assert.areEqual('PMS', EnrollmentUtils.deriveRegisterSource('pms - china'),
            'Match is case-insensitive, same as deriveRegisterSourceType');
        Assert.areEqual('PMS', EnrollmentUtils.deriveRegisterSource('PMS'),
            'Plain PMS is unchanged');
        Assert.areEqual('PMS - NonChina', EnrollmentUtils.deriveRegisterSource('PMS - NonChina'),
            'PMS - NonChina is untouched — only the China variant collapses');
        Assert.areEqual('Employee Portal', EnrollmentUtils.deriveRegisterSource('Employee Portal'),
            'Non-PMS sources pass through unchanged');
        Assert.isNull(EnrollmentUtils.deriveRegisterSource(null), 'Blank source stays null');
    }

    // ─── deriveRegisterSourceType / deriveEnrollMethod (2026-07-15, per BG) ──

    @isTest
    static void testDeriveRegisterSourceType_MapsAllChannels() {
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA,
            EnrollmentUtils.deriveRegisterSourceType(VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER),
            'Partner (Visa bulk) maps to Visa');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_VISA,
            EnrollmentUtils.deriveRegisterSourceType('VISA VIP A'),
            'Legacy VISA VIP A source maps to Visa');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_CHINA,
            EnrollmentUtils.deriveRegisterSourceType('PMS - China'),
            'PMS - China maps to PMS - China');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_NONCHINA,
            EnrollmentUtils.deriveRegisterSourceType('PMS'),
            'Plain PMS maps to PMS - NonChina');
        Assert.areEqual(LoyaltyProgramMemberConstants.SOURCE_TYPE_PMS_NONCHINA,
            EnrollmentUtils.deriveRegisterSourceType('PMS - Thailand'),
            'Any other PMS-prefixed source maps to PMS - NonChina');
        Assert.isNull(EnrollmentUtils.deriveRegisterSourceType('Employee Portal'),
            'Channels outside the picklist values derive null');
        Assert.isNull(EnrollmentUtils.deriveRegisterSourceType(null), 'Blank source derives null');
    }

    @isTest
    static void testDeriveEnrollMethod_ChinaGateAndEmailDefault() {
        Assert.areEqual('Mobile', EnrollmentUtils.deriveEnrollMethod('PMS - China', 'Mobile'),
            'PMS - China honours the payload enrolMethod');
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT,
            EnrollmentUtils.deriveEnrollMethod('PMS - China', null),
            'A China payload without an enrolMethod falls back to the Email default');
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT,
            EnrollmentUtils.deriveEnrollMethod('PMS', 'Mobile'),
            'Non-China PMS ignores the payload enrolMethod — Email default');
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT,
            EnrollmentUtils.deriveEnrollMethod(VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER, null),
            'Visa (Partner) enrollments record the Email default');
        Assert.areEqual(LoyaltyProgramMemberConstants.ENROLL_METHOD_DEFAULT,
            EnrollmentUtils.deriveEnrollMethod(null, 'Mobile'),
            'Blank source records the Email default');
    }

    @isTest
    static void testProcessMemberEnrollment_PMSChinaSource_CreatesGuestPMSId() {
        // 'PMS - China' starts with 'PMS' — GuestPMSId__c must still be created.
        Account account = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            account,
            'PMS - China',
            property.Hotel_Id__c,
            'GUEST001',
            null,
            null,
            null,
            null
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created');
        List<GuestPMSId__c> pmsIds = [SELECT Id FROM GuestPMSId__c];
        Assert.isTrue(pmsIds.size() > 0, 'GuestPMSId__c should be created for PMS - China source');
    }

    @isTest
    static void testCreateLoyaltyProgramMember_NullHotelId_NullSource() {
        // Covers the null-hotelId branch (RegisterProperty not set) and null source → Active status.
        Account account = [SELECT Id, PersonContactId FROM Account LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.createLoyaltyProgramMember(account, null, null);
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created');
        Assert.areEqual('Active', member.MemberStatus, 'Null source should produce Active status');
    }

    @isTest
    static void testProcessMemberEnrollment_OrphanedGstDeletion() {
        // Covers the orphaned-GST deletion branch inside insertGuestPMSId:
        // an existing _GST record occupies the rename target, so it must be deleted first.
        Account existingAccount = [SELECT Id, FirstName, LastName, PersonEmail, PersonMobilePhone, PersonContactId, Description FROM Account LIMIT 1];
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        String hotelId    = property.Hotel_Id__c;
        String guestPMSID = 'GUEST001';
        String uniqueKey  = hotelId + '_' + guestPMSID;

        // The conflicting "main" record (triggers the DUPLICATE_VALUE)
        Account guestAcc1 = new Account(FirstName = 'Guest', LastName = 'Conflict', PersonEmail = 'g1@test.com');
        insert guestAcc1;
        GuestPMSId__c conflictingMain = new GuestPMSId__c(
            Account__c   = guestAcc1.Id,
            isPrimary__c = true,
            ParentId__c  = uniqueKey,
            ChildId__c   = uniqueKey,
            CombineId__c = uniqueKey + uniqueKey,
            UnifyId__c   = uniqueKey + uniqueKey
        );
        insert conflictingMain;

        // An orphaned _GST record that occupies the rename target key
        Account guestAcc2 = new Account(FirstName = 'Guest', LastName = 'Orphan', PersonEmail = 'g2@test.com');
        insert guestAcc2;
        String gstCombineId = uniqueKey + uniqueKey + '_GST';
        GuestPMSId__c orphanedGst = new GuestPMSId__c(
            Account__c   = guestAcc2.Id,
            isPrimary__c = false,
            ParentId__c  = uniqueKey + '_GST',
            ChildId__c   = uniqueKey + '_GST',
            CombineId__c = gstCombineId,
            UnifyId__c   = gstCombineId
        );
        insert orphanedGst;

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            existingAccount, 'PMS', hotelId, guestPMSID
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created despite orphaned GST');
        List<GuestPMSId__c> orphanCheck = [SELECT Id FROM GuestPMSId__c WHERE Id = :orphanedGst.Id];
        Assert.areEqual(0, orphanCheck.size(), 'Orphaned GST record should have been deleted');
    }

    @isTest
    static void testProcessMemberEnrollment_EightArg_StubAccount_NoClone() {
        // Account with no Id (stub created in EnrollmentListener for new guests) — no clone, no reparent.
        Account stub = new Account(
            FirstName  = 'Stub',
            LastName   = 'Guest',
            PersonMobilePhone = '+85291234567'
        );
        Property__c property = [SELECT Id, Hotel_Id__c FROM Property__c LIMIT 1];

        LoyaltyMembershipSelector.setInstance(new LoyaltyMembershipSelectorMock());
        ReservationSelector.setInstance(new ReservationSelectorMock());

        Test.startTest();
        LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
            stub, 'PMS', property.Hotel_Id__c, 'GUEST999', null, null, null, null
        );
        Test.stopTest();

        Assert.isNotNull(member.Id, 'LPM should be created for stub account');
        List<Account> created = [SELECT Id FROM Account WHERE LastName = 'Guest'];
        Assert.areEqual(1, created.size(), 'Only one account should exist — no clone for stub');
    }
}
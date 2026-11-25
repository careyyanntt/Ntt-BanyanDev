@isTest
public class ReservationSelectorTest {
    // Minimal mock that implements the full interface. Tests exercise both the
    // default (real) implementation and a mock implementation set via setInstance.
    public virtual class ReservationSelectorMock implements ReservationSelector.IReservationSelector{
        public List<Reservation__c> reservationsToReturn = new List<Reservation__c>();
        public List<ReservationMasterData__c> masterDataToReturn = new List<ReservationMasterData__c>();
        public Map<Id, List<Reservation__c>> reservationsByContact = new Map<Id, List<Reservation__c>>();
        public Set<Id> existingMasterDataIdsToReturn = new Set<Id>();

        public virtual List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId){
            return reservationsToReturn;
        }
        public virtual Reservation__c selectReservationByCombinedKey(String combinedKey){
            return reservationsToReturn.isEmpty() ? null : reservationsToReturn[0];
        }
        public virtual List<Reservation__c> selectReservationByAccountId(Id accountId){
            return reservationsToReturn;
        }
        public virtual List<Reservation__c> selectReservationToday(){
            return reservationsToReturn;
        }
        public virtual List<Reservation__c> selectMemberReservationToday(){
            return reservationsToReturn;
        }
        public virtual List<Reservation__c> selectQualifyReservationByAccountId(Id accountId){
            return reservationsToReturn;
        }
        public virtual List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId, String excludeKey){
            return reservationsToReturn;
        }
        public virtual List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds, Date startFromDate){
            return reservationsToReturn;
        }
        public virtual Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds){
            return reservationsByContact;
        }
        public virtual List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys){
            return masterDataToReturn;
        }
        public virtual List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate){
            return reservationsToReturn;
        }
        public virtual List<EmailOTA__c> selectAllOTADomain(){
            return new List<EmailOTA__c>();
        }
        public virtual Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids){
            return existingMasterDataIdsToReturn;
        }
    }

    @isTest
    static void defaultImplementation_calls_shouldNotThrow() {
        // Call a subset of methods on the real implementation to ensure queries are valid.
        // These calls are expected to execute without uncaught exceptions in test context.
        Test.startTest();
        ReservationSelector.selectAllRelatedReservationsByAccountId(null);
        ReservationSelector.selectReservationByCombinedKey(null);
        ReservationSelector.selectReservationByAccountId(null);
        ReservationSelector.selectReservationToday();
        ReservationSelector.selectMemberReservationToday();
        ReservationSelector.selectQualifyReservationByAccountId(null);
        ReservationSelector.selectQualifyReservationByAccountIdThisYear(null, '');
        ReservationSelector.selectQualifyReservationByAccountIdAndDate(new Set<Id>(), Date.today());
        ReservationSelector.selectQualifyCheckInReservationByContactIds(new Set<Id>());
        ReservationSelector.selectReservationMasterdataByKey(new Set<String>());
        ReservationSelector.selectQualifyReservationOverlaspe(null, Date.today(), Date.today());
        ReservationSelector.selectAllOTADomain();
        ReservationSelector.selectExistingReservationMasterDataIds(new Set<Id>());
        Test.stopTest();
    }

    // selectExistingReservationMasterDataIds against the real implementation — a real
    // ReservationMasterData__c record's Id must come back, an unrelated fabricated Id must not.
    @isTest
    static void selectExistingReservationMasterDataIds_realImplementation_returnsOnlyExistingIds(){
        ReservationMasterData__c realRecord = new ReservationMasterData__c(
            FieldName__c = 'RoomType',
            ExternalKey__c = 'ROOMTYPE-TEST-' + Datetime.now().getTime(),
            Description__c = 'Test Room Type'
        );
        insert realRecord;
        Id fabricatedId = 'a0X000000000000AAA';

        Test.startTest();
        Set<Id> existing = ReservationSelector.selectExistingReservationMasterDataIds(new Set<Id>{ realRecord.Id, fabricatedId });
        Test.stopTest();

        Assert.isTrue(existing.contains(realRecord.Id), 'The real record must be reported as existing');
        Assert.isFalse(existing.contains(fabricatedId), 'A fabricated/dangling Id must not be reported as existing');
    }

    @isTest
    static void selectExistingReservationMasterDataIds_NullOrEmpty_ReturnsEmptySet(){
        Test.startTest();
        Set<Id> resultForNull = ReservationSelector.selectExistingReservationMasterDataIds(null);
        Set<Id> resultForEmpty = ReservationSelector.selectExistingReservationMasterDataIds(new Set<Id>());
        Test.stopTest();

        Assert.areEqual(0, resultForNull.size(), 'A null input must return an empty set, not throw or query');
        Assert.areEqual(0, resultForEmpty.size(), 'An empty input must return an empty set');
    }

    @isTest
    static void mockInstance_isUsed_by_static_wrappers() {
        // Arrange
        ReservationSelectorMock mock = new ReservationSelectorMock();
        Reservation__c sample = new Reservation__c(Name='T1', IsQualifiedStay__c=true, Arrival_Date__c=Date.today());
        mock.reservationsToReturn.add(sample);

        // Sanity: set the mock instance
        ReservationSelector.setInstance(mock);

        // Act & Assert: wrapper methods should return the mock data
        List<Reservation__c> allRelated = ReservationSelector.selectAllRelatedReservationsByAccountId(UserInfo.getUserId());
        Assert.areEqual(1, allRelated.size(), 'selectAllRelatedReservationsByAccountId should return mock data');

        Reservation__c byCombinedKey = ReservationSelector.selectReservationByCombinedKey('anyKey');
        Assert.areEqual(sample, byCombinedKey, 'selectReservationByCombinedKey should return mock data');

        List<Reservation__c> byAccount = ReservationSelector.selectReservationByAccountId(UserInfo.getUserId());
        Assert.areEqual(1, byAccount.size(), 'selectReservationByAccountId should return mock data');

        List<Reservation__c> today = ReservationSelector.selectReservationToday();
        Assert.areEqual(1, today.size(), 'selectReservationToday should return mock data');

        List<Reservation__c> memberToday = ReservationSelector.selectMemberReservationToday();
        Assert.areEqual(1, memberToday.size(), 'selectMemberReservationToday should return mock data');

        List<Reservation__c> qualify = ReservationSelector.selectQualifyReservationByAccountId(UserInfo.getUserId());
        Assert.areEqual(1, qualify.size(), 'selectQualifyReservationByAccountId should return mock data');

        List<Reservation__c> qualifyThisYear = ReservationSelector.selectQualifyReservationByAccountIdThisYear(UserInfo.getUserId(), '');
        Assert.areEqual(1, qualifyThisYear.size(), 'selectQualifyReservationByAccountIdThisYear should return mock data');

        List<Reservation__c> qualifyByDate = ReservationSelector.selectQualifyReservationByAccountIdAndDate(new Set<Id>{UserInfo.getUserId()}, Date.today());
        Assert.areEqual(1, qualifyByDate.size(), 'selectQualifyReservationByAccountIdAndDate should return mock data');

        Map<Id, List<Reservation__c>> byContact = ReservationSelector.selectQualifyCheckInReservationByContactIds(new Set<Id>{UserInfo.getUserId()});
        // mock returns empty map by default
        Assert.areEqual(0, byContact.size(), 'selectQualifyCheckInReservationByContactIds should return our mock map');

        List<ReservationMasterData__c> masterData = ReservationSelector.selectReservationMasterdataByKey(new Set<String>{'X'});
        Assert.areEqual(0, masterData.size(), 'selectReservationMasterdataByKey should return mock master data list');

        List<Reservation__c> overlap = ReservationSelector.selectQualifyReservationOverlaspe(UserInfo.getUserId(), Date.today(), Date.today());
        Assert.areEqual(1, overlap.size(), 'selectQualifyReservationOverlaspe should return mock data');

        List<EmailOTA__c> ota = ReservationSelector.selectAllOTADomain();
        Assert.areEqual(0, ota.size(), 'selectAllOTADomain returns empty mock list');
    }
}
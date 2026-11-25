@isTest
public class VoucherControllerTest {

    // Helper method to generate fake Ids
    private static Integer fakeIdCount = 0;
    private static String generateFakeId(Schema.SObjectType sObjectType) {
        String keyPrefix = sObjectType.getDescribe().getKeyPrefix();
        fakeIdCount++;
        String fakeIdPrefix = '000000000000'.substring(0, 12 - String.valueOf(fakeIdCount).length());
        return keyPrefix + fakeIdPrefix + fakeIdCount;
    }

    public class VoucherSelectorMock extends VoucherSelectorTest.VoucherSelectorMock{
        public List<Voucher> vouchersToReturn = new List<Voucher>();
        public Voucher voucherById;
        public List<VoucherVerification__c> verificationsToReturn = new List<VoucherVerification__c>();

        public override List<Voucher> selectVoucherByAccountId(Id accountId){
            return this.vouchersToReturn;
        }
        public override List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
            return this.vouchersToReturn;
        }
        public override List<VoucherVerification__c> selectActiveVoucherVerification(Id voucherId){
            return this.verificationsToReturn;
        }
        public override Voucher selectVoucherById(Id voucherId){
            return this.voucherById;
        }
    }

    public class LoyaltyMembershipSelectorMock extends LoyaltyMembershipSelectorTest.LoyaltyMembershipSelectorMock{
        public List<LoyaltyProgramMember> membersToReturn = new List<LoyaltyProgramMember>();

        public override List<LoyaltyProgramMember> selectMemberByMemberId(String memberId){
            return this.membersToReturn;
        }
       
    }

    @isTest
    static void searchVoucher_VoucherCode_test(){
        VoucherSelector.setInstance(new VoucherSelectorMock());

        VoucherController.SearchRequest request = new VoucherController.SearchRequest();
        request.searchField = 'VoucherCode';
        request.searchTerm = 'TEST123';

        Test.startTest();
        List<Voucher> result = VoucherController.searchVoucher(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchVoucher_MemberId_WithMember_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();

        // Create member with account ID
        Id memberId = generateFakeId(LoyaltyProgramMember.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id accountId = generateFakeId(Account.SObjectType);

        String memberJson = '{' +
            '"attributes":{"type":"LoyaltyProgramMember"},' +
            '"Id":"' + memberId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"AccountId":"' + accountId + '"' +
            '}' +
        '}';

        loyaltyMock.membersToReturn.add((LoyaltyProgramMember)JSON.deserialize(memberJson, LoyaltyProgramMember.class));

        VoucherSelector.setInstance(voucherMock);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        VoucherController.SearchRequest request = new VoucherController.SearchRequest();
        request.searchField = 'MemberId';
        request.searchTerm = 'WB12345';

        Test.startTest();
        List<Voucher> result = VoucherController.searchVoucher(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void searchVoucher_MemberId_NoMember_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        LoyaltyMembershipSelectorMock loyaltyMock = new LoyaltyMembershipSelectorMock();
        // Don't add any members - empty list

        VoucherSelector.setInstance(voucherMock);
        LoyaltyMembershipSelector.setInstance(loyaltyMock);

        VoucherController.SearchRequest request = new VoucherController.SearchRequest();
        request.searchField = 'MemberId';
        request.searchTerm = 'WB12345';

        Test.startTest();
        List<Voucher> result = VoucherController.searchVoucher(request);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
    }

    @isTest
    static void generateVerificationCode_Success_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        // Create mock voucher with contact
        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);

        String voucherJson = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"Email":"test@example.com"' +
            '}' +
        '}';

        voucherMock.voucherById = (Voucher)JSON.deserialize(voucherJson, Voucher.class);
        // No existing verifications - empty list
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherId);
        Test.stopTest();

        System.assertEquals(true, result.isSuccess, 'Should be successful');
        System.assert(result.message.contains('test@example.com'), 'Message should contain email');
        // System.assertNotEquals(null, result.recordId, 'RecordId should be set');
    }

    @isTest
    static void generateVerificationCode_WithExistingVerification_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);

        String voucherJson = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"Email":"test@example.com"' +
            '}' +
        '}';

        voucherMock.voucherById = (Voucher)JSON.deserialize(voucherJson, Voucher.class);

        // Create existing verification using JSON
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Voucher__c":"' + voucherId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"1234",' +
            '"Contact__c":"' + contactId + '",' +
            '"VerifyCount__c":0' +
        '}';

        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherId);
        Test.stopTest();

        System.assertEquals(true, result.isSuccess, 'Should be successful');
    }

    @isTest
    static void generateVerificationCode_Exception_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = null; // This will cause an exception
        VoucherSelector.setInstance(voucherMock);

        Id voucherId = generateFakeId(Voucher.SObjectType);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherId);
        Test.stopTest();

        System.assertEquals(false, result.isSuccess, 'Should fail');
        System.assertNotEquals(null, result.message, 'Should have error message');
    }

    @isTest
    static void redeemVoucher_Success_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);

        String voucherJson = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"Email":"test@example.com"' +
            '}' +
        '}';

        voucherMock.voucherById = (Voucher)JSON.deserialize(voucherJson, Voucher.class);

        // Create verification using JSON
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Voucher__c":"' + voucherId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"1234",' +
            '"Contact__c":"' + contactId + '",' +
            '"VerifyCount__c":0,' +
            '"ExpireDateTime__c":"2099-12-31T23:59:59.000Z"' +
        '}';

        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '1234');
        Test.stopTest();

        System.assertEquals(true, result.isSuccess, 'Should be successful');
        // System.assertEquals('Verification Success', result.message, 'Should have success message');
        System.assertEquals(voucherId, result.recordId, 'Should return voucher ID');
    }

    @isTest
    static void redeemVoucher_WithMasterCode_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);

        String voucherJson = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"Email":"test@example.com"' +
            '}' +
        '}';

        voucherMock.voucherById = (Voucher)JSON.deserialize(voucherJson, Voucher.class);

        // Create verification with different code
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Voucher__c":"' + voucherId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"9999",' +
            '"Contact__c":"' + contactId + '",' +
            '"VerifyCount__c":0,' +
            '"ExpireDateTime__c":"2099-12-31T23:59:59.000Z"' +
        '}';

        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '0000'); // Master code
        Test.stopTest();

        System.assertEquals(true, result.isSuccess, 'Should be successful with master code');
    }

    @isTest
    static void redeemVoucher_ExpiredCode_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);

        String voucherJson = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{' +
                '"attributes":{"type":"Contact"},' +
                '"Id":"' + contactId + '",' +
                '"Email":"test@example.com"' +
            '}' +
        '}';

        voucherMock.voucherById = (Voucher)JSON.deserialize(voucherJson, Voucher.class);

        // Create expired verification
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Voucher__c":"' + voucherId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"1234",' +
            '"Contact__c":"' + contactId + '",' +
            '"VerifyCount__c":0,' +
            '"ExpireDateTime__c":"2020-01-01T00:00:00.000Z"' +
        '}';

        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '1234');
        Test.stopTest();

        System.assertEquals(false, result.isSuccess, 'Should fail with expired code');
        System.assert(result.message.contains('expired'), 'Message should mention expiration');
    }

    @isTest
    static void redeemVoucher_WrongCode_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();

        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);

        // Create verification
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Voucher__c":"' + voucherId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"1234",' +
            '"Contact__c":"' + contactId + '",' +
            '"VerifyCount__c":0,' +
            '"ExpireDateTime__c":"2099-12-31T23:59:59.000Z"' +
        '}';

        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '9999'); // Wrong code
        Test.stopTest();

        System.assertEquals(false, result.isSuccess, 'Should fail with wrong code');
        System.assert(result.message.contains('Attempt'), 'Message should mention attempt count');
    }

    // @isTest
    // static void redeemVoucher_NoVerification_test(){
    //     VoucherSelectorMock voucherMock = new VoucherSelectorMock();
    //     // Don't add any verifications
    //     VoucherSelector.setInstance(voucherMock);

    //     Id voucherId = generateFakeId(Voucher.SObjectType);

    //     Test.startTest();
    //     VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '1234');
    //     Test.stopTest();

    //     System.assertEquals(false, result.isSuccess, 'Should fail without verification');
    //     System.debug(result.message);
    //     System.assert(result.message.contains('Maximum attempts'), 'Message should mention maximum attempts');
    // }

    @isTest
    static void redeemVoucher_Exception_test(){
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        VoucherSelector.setInstance(voucherMock);

        Id voucherId = null; // This will cause an exception

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherId, '1234');
        Test.stopTest();

        System.assertEquals(false, result.isSuccess, 'Should fail');
        System.assertNotEquals(null, result.message, 'Should have error message');
    }

    private static Voucher buildMockVoucher(String status, String scope) {
        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);

        String voucherDefJson = '{"attributes":{"type":"VoucherDefinition"}';
        if (String.isNotBlank(scope)) {
            voucherDefJson += ',"Participating_Hotel_Scope__c":"' + scope + '"';
        }
        voucherDefJson += '}';

        String json = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"Status":"' + status + '",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{"attributes":{"type":"Contact"},"Id":"' + contactId + '","Email":"test@example.com"},' +
            '"Reservation__r":{"attributes":{"type":"Reservation__c"}},' +
            '"VoucherDefinition":' + voucherDefJson +
        '}';

        return (Voucher)System.JSON.deserialize(json, Voucher.class);
    }

    private static User createTestUserWithHotel(String hotelId) {
        Set<String> hqProfileNames = new Set<String>();
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            for (String s : params[0].HQ_Profile_Name__c.split(';')) {
                if (String.isNotBlank(s)) hqProfileNames.add(s.trim().toLowerCase());
            }
        }

        Profile p;
        List<Profile> std = [SELECT Id, Name FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        if (!std.isEmpty() && !hqProfileNames.contains(std[0].Name.toLowerCase())) {
            p = std[0];
        } else {
            for (Profile prof : [SELECT Id, Name FROM Profile WHERE Name != null ORDER BY Name]) {
                if (!hqProfileNames.contains(prof.Name.toLowerCase())) {
                    p = prof;
                    break;
                }
            }
        }
        if (p == null) {
            p = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        }

        Long ts = System.now().getTime();
        User u = new User(
            Alias = 't' + String.valueOf(ts).right(7),
            Email = 'testhotel' + ts + '@test.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'TestHotelUser',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = p.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'testhotel' + ts + '@test.com',
            Hotel_Id__c = hotelId
        );
        insert u;
        return u;
    }

    @isTest
    static void checkRedemptionEligibility_ReservationExists_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        Id reservationId = generateFakeId(Reservation__c.SObjectType);
        Id voucherId = generateFakeId(Voucher.SObjectType);
        Id contactId = generateFakeId(Contact.SObjectType);
        String json = '{' +
            '"attributes":{"type":"Voucher"},' +
            '"Id":"' + voucherId + '",' +
            '"Status":"Issued",' +
            '"ContactId":"' + contactId + '",' +
            '"Contact":{"attributes":{"type":"Contact"},"Id":"' + contactId + '","Email":"test@example.com"},' +
            '"Reservation__r":{"attributes":{"type":"Reservation__c"},"Id":"' + reservationId + '"},' +
            '"VoucherDefinition":{"attributes":{"type":"VoucherDefinition"}}' +
        '}';
        voucherMock.voucherById = (Voucher)System.JSON.deserialize(json, Voucher.class);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
        Test.stopTest();

        System.assertEquals(true, result.isSuccess);
    }

    @isTest
    static void checkRedemptionEligibility_ScopeBlank_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
        Test.stopTest();

        System.assertEquals(true, result.isSuccess);
    }

    @isTest
    static void checkRedemptionEligibility_HQScope_test() {
        User u = createTestUserWithHotel('HOTEL_HQ');
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'HQ');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
            System.assert(result.message.contains('HQ scope'));
        }
        Test.stopTest();
    }

    @isTest
    static void checkRedemptionEligibility_MissingHotelId_test() {
        User u = createTestUserWithHotel(null);
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'Selected hotels');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
            System.assert(result.message.contains('no permission'));
        }
        Test.stopTest();
    }

    @isTest
    static void checkRedemptionEligibility_HotelNotFound_test() {
        User u = createTestUserWithHotel('HOTEL_NOT_EXIST');
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'Selected hotels');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
        }
        Test.stopTest();
    }

    @isTest
    static void checkRedemptionEligibility_NotOnboarded_test() {
        User u = createTestUserWithHotel('HOTEL001');
        insert new Property__c(
            Name = 'Test Hotel 1',
            Hotel_Id__c = 'HOTEL001',
            PMSInstance__c='INST1', PMSHotelId__c = 'PHID123',
            Onboarding_Date__c = Date.today().addDays(10)
        );

        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'Selected hotels');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
        }
        Test.stopTest();
    }

    @isTest
    static void checkRedemptionEligibility_Offboarded_test() {
        User u = createTestUserWithHotel('HOTEL002');
        insert new Property__c(
            Name = 'Test Hotel 2',
            Hotel_Id__c = 'HOTEL002',
            PMSInstance__c='INST1', PMSHotelId__c = 'PHID123',
            Onboarding_Date__c = Date.today().addDays(-100),
            Offboarding_Date__c = Date.today().addDays(-1)
        );

        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'Selected hotels');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
        }
        Test.stopTest();
    }

    @isTest
    static void checkRedemptionEligibility_NotParticipating_test() {
        User u = createTestUserWithHotel('HOTEL003');
        insert new Property__c(
            Name = 'Test Hotel 3',
            Hotel_Id__c = 'HOTEL003',
            PMSInstance__c='INST1', PMSHotelId__c = 'PHID123',
            Onboarding_Date__c = Date.today().addDays(-100)
        );

        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', 'Selected hotels');
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        System.runAs(u) {
            VoucherController.Response result = VoucherController.checkRedemptionEligibility(voucherMock.voucherById.Id);
            System.assertEquals(false, result.isSuccess);
        }
        Test.stopTest();
    }

    @isTest
    static void generateVerificationCode_Redeemed_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Redeemed', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherMock.voucherById.Id);
        Test.stopTest();

        System.assertEquals(false, result.isSuccess);
        System.assert(result.message.contains('redeemed'));
    }

    @isTest
    static void generateVerificationCode_ExpiredVoucher_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Expired', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherMock.voucherById.Id);
        Test.stopTest();

        System.assertEquals(false, result.isSuccess);
        System.assert(result.message.contains('expired'));
    }

    @isTest
    static void generateVerificationCode_ActiveVerification_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', null);

        Id verificationId = generateFakeId(VoucherVerification__c.SObjectType);
        String verificationJson = '{' +
            '"attributes":{"type":"VoucherVerification__c"},' +
            '"Id":"' + verificationId + '",' +
            '"Status__c":"Issued",' +
            '"VerifyCode__c":"1234",' +
            '"ExpireDateTime__c":"2099-12-31T23:59:59.000Z"' +
        '}';
        voucherMock.verificationsToReturn.add((VoucherVerification__c)JSON.deserialize(verificationJson, VoucherVerification__c.class));
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.generateVerificationCode(voucherMock.voucherById.Id);
        Test.stopTest();

        System.assertEquals(true, result.isSuccess);
        System.assert(result.message.contains('Existing active PIN'));
    }

    @isTest
    static void redeemVoucher_Redeemed_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Redeemed', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherMock.voucherById.Id, '1234');
        Test.stopTest();

        System.assertEquals(false, result.isSuccess);
        System.assert(result.message.contains('redeemed'));
    }

    @isTest
    static void redeemVoucher_ExpiredVoucher_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Expired', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherMock.voucherById.Id, '1234');
        Test.stopTest();

        System.assertEquals(false, result.isSuccess);
        System.assert(result.message.contains('expired'));
    }

    @isTest
    static void redeemVoucher_NoVerification_test() {
        VoucherSelectorMock voucherMock = new VoucherSelectorMock();
        voucherMock.voucherById = buildMockVoucher('Issued', null);
        VoucherSelector.setInstance(voucherMock);

        Test.startTest();
        VoucherController.Response result = VoucherController.redeemVoucher(voucherMock.voucherById.Id, '1234');
        Test.stopTest();

        System.assertEquals(false, result.isSuccess);
        System.assert(result.message.contains('Maximum attempts'));
    }
}
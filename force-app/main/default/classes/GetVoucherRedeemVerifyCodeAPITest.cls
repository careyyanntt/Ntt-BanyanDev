/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-23:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class GetVoucherRedeemVerifyCodeAPITest {
    private static final String TEST_ACCOUNT_NAME = 'Test Member Account';
    private static final String TEST_CONTACT_NAME = 'Test Related Contact';
    private static final String TEST_VOUCHER_CODE = 'TEST_VOUCHER_001';

    @isTest 
    static void testEmptyRequestBody() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        req.requestBody = Blob.valueOf('');
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_BODY', err.get('code'));
    }

    @isTest 
    static void testMissingAccountId() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'voucherId' => '0kDBS00000001PI2AY'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_ACCOUNT_ID', err.get('code'));
    }

    @isTest 
    static void testMissingVoucherId() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => '001BS00001azQ5CYAU'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_VOUCHER_ID', err.get('code'));
    }

    @isTest 
    static void testInvalidAccountId() {
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => '001BS00001azQ5CAAA', 'voucherId' => '0kDBS00000001PI2AY'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('NO_ACCOUNT_FOUND', err.get('code'));
    }

    @isTest 
    static void testInvalidVoucher() {

        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => '0k0000000000000000'});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('NO_VOUCHER_FOUND', err.get('code'));

    }

    @isTest 
    static void testVoucherAlreadyRedeemed() {

        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        Contact con = new Contact(
            LastName = TEST_CONTACT_NAME,
            AccountId = acc.Id
        );
        insert con;

        Voucher vouRedeemed = new Voucher(
            VoucherCode = TEST_VOUCHER_CODE + '__Redeemed',
            Status = 'Redeemed',
            ContactId = con.Id,
            EffectiveDate = Date.today().addDays(-2)
        );
        insert vouRedeemed;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => vouRedeemed.Id});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('NO_ACTIVE_VOUCHER', err.get('code'));
    }

    @isTest 
    static void testVoucherNoContact() {

        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        Voucher vouNoContact = new Voucher( 
            VoucherCode = 'TEST_NO_CONTACT',
            Status = 'Issued',
            EffectiveDate = Date.today()
        );
        insert vouNoContact;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => vouNoContact.Id});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MISSING_CONTACT', err.get('code'));

    }

    @isTest 
    static void testVoucherNotRelatedContact() {

        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        Account accOther = new Account(name = 'Other Test Account');
        insert accOther;

        Contact conOther = new Contact(
            LastName = 'Other Con',
            AccountId = accOther.Id

        );
        insert conOther;

        Voucher vouNotRelatedCon = new Voucher(
            VoucherCode = TEST_VOUCHER_CODE + '_NoRelatedCon',
            Status = 'Issued',
            ContactId = conOther.Id,
            EffectiveDate = Date.today()
        );
        insert vouNotRelatedCon;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => vouNotRelatedCon.Id});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(400, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        Map<String, Object> err = (Map<String, Object>)res.get('error');
        System.assertEquals('MAPPING_ERROR', err.get('code'));
    }

   @isTest 
    static void testGeneratenNewVerifyCode() {

        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        Contact con = new Contact(
            LastName = TEST_CONTACT_NAME,
            AccountId = acc.Id
        );
        insert con;

        Voucher voucherExpiredCode = new Voucher(
            VoucherCode = TEST_VOUCHER_CODE + '_ExpiredCode',
            Status = 'Issued',
            ContactId = con.Id,
            EffectiveDate = Date.today().addDays(-1)
        );
        insert voucherExpiredCode;

        VoucherVerification__c  expiredVerify  = new VoucherVerification__c(
            Voucher__c = voucherExpiredCode.Id,
            VerifyCode__c = '5678',
            IssuedDateTime__c = System.Now().addMinutes(-20),
            ExpireDateTime__c = System.Now().addMinutes(-5),
            Status__c = 'Issued',
            VerifyCount__c = 1,
            Contact__c = con.Id
        );
        insert expiredVerify;
        
        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => voucherExpiredCode.Id});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(200, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        System.assertEquals(true, res.get('success'));
        Map<String, Object> data = (Map<String, Object>)res.get('data');
        System.assertNotEquals(null, data.get('VerifyCode__c'));

        List<VoucherVerification__c> oldVerify = [
            SELECT Id, Status__c 
            FROM VoucherVerification__c 
            WHERE Voucher__c = :voucherExpiredCode.Id AND VerifyCode__c = '5678'
        ];
        System.assertEquals(1, oldVerify.size());
        System.assertEquals('Obsoleted', oldVerify[0].Status__c);
    }

    @isTest 
    static void testReuseExistingValidVerifyCode() {
        Account acc = new Account(name = TEST_ACCOUNT_NAME);
        insert acc;

        Contact con = new Contact(
            LastName = TEST_CONTACT_NAME,
            AccountId = acc.Id
        );
        insert con;

        Voucher vouHasValidCode = new Voucher(
            VoucherCode = TEST_VOUCHER_CODE + '_HasCode',
            Status = 'Issued',
            ContactId = con.Id,
            EffectiveDate = Date.today()
        );
        insert vouHasValidCode;

        VoucherVerification__c  validVerify = new VoucherVerification__c(
            Voucher__c = vouHasValidCode.Id,
            VerifyCode__c = '1234',
            IssuedDateTime__c = System.Now(),
            ExpireDateTime__c = System.Now().addMinutes(15),
            Status__c = 'Issued',
            VerifyCount__c = 1,
            Contact__c = con.Id
        );
        insert validVerify;

        RestRequest req = new RestRequest();
        RestResponse resp = new RestResponse();
        String body = JSON.serialize(new Map<String, String>{'accountId' => acc.Id, 'voucherId' => vouHasValidCode.Id});
        req.requestBody = Blob.valueOf(body);
        RestContext.request = req;
        RestContext.response = resp;

        Test.startTest();
        GetVoucherRedeemVerifyCodeAPI.getVoucherRedeemVerifyCode();
        Test.stopTest();

        System.assertEquals(200, resp.statusCode);
        Map<String, Object> res = (Map<String, Object>)JSON.deserializeUntyped(resp.responseBody.toString());
        System.assertEquals(true, res.get('success'));
        Map<String, Object> data = (Map<String, Object>)res.get('data');
        System.assertEquals('1234', data.get('VerifyCode__c'));
    }

}
/**
 * Tests for VoucherRedeemNotificationQueueable.
 *
 * Coverage-only: exercises the happy path (Verified + CBS verification with a
 * valid AccountId) end-to-end so the Queueable's SOQL, payload build, callout,
 * and log insert all execute at least once. No negative-branch assertions.
 */
@IsTest
public with sharing class VoucherRedeemNotificationQueueableTest {

    private class MockHttpSuccess implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"code":"success","message":"Voucher redemption received"}');
            return res;
        }
    }

    @IsTest
    static void testExecute_CBSVerifiedVerification() {
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccess());

        Account acc = new Account(Name = 'TEST_ACCOUNT_NAME');
        insert acc;

        Contact con = new Contact(
            LastName = 'TEST_CONTACT_NAME',
            AccountId = acc.Id
        );
        insert con;

        Voucher voucher = new Voucher(
            VoucherCode = 'CBSTESTCODE',
            Status = 'Issued',
            ContactId = con.Id,
            EffectiveDate = Date.today().addDays(-1)
        );
        insert voucher;

        VoucherVerification__c verify = new VoucherVerification__c(
            Voucher__c = voucher.Id,
            VerifyCode__c = '5678',
            IssuedDateTime__c = System.Now().addMinutes(-20),
            ExpireDateTime__c = System.Now().addMinutes(-5),
            Status__c = 'Verified',
            Verification_Source__c = 'CBS',
            VerifyCount__c = 1,
            Contact__c = con.Id
        );
        insert verify;

        Test.startTest();
        System.enqueueJob(new VoucherRedeemNotificationQueueable(new List<Id>{ verify.Id }));
        Test.stopTest();
    }
}
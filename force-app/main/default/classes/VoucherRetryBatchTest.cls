@IsTest
global class VoucherRetryBatchTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Contact con = new Contact(LastName = 'Test', AccountId = acc.Id, MobilePhone = '13800138000');
        insert con;

        LoyaltyProgram prog = new LoyaltyProgram(Name = 'Test Program');
        insert prog;

        LoyaltyProgramMember member = new LoyaltyProgramMember(
            MembershipNumber = 'WB0000001',
            ContactId = con.Id,
            ProgramId = prog.Id,
            MemberStatus = 'Active',
            EnrollmentDate = Date.today()
        );
        insert member;

        VoucherDefinition def = new VoucherDefinition(
            Name = 'Test Def',
            EffectiveDate = Date.today(),
            ExpirationDate = Date.today().addDays(30),
            ExpirationType = 'FixedDate',
            Type = 'FixedValue',
            FaceValue = 10
        );
        insert def;

        List<Voucher> vouchers = new List<Voucher>();
        for (Integer i = 0; i < 5; i++) {
            Voucher v = new Voucher(
                Status = 'Issued',
                VoucherDefinitionId = def.Id,
                LoyaltyProgramMemberId = member.Id,
                ContactId = con.Id,
                AccountId = acc.Id,
                VoucherCode = 'CODE' + i,
                EffectiveDate = Date.today(),
                ExpirationDate = Date.today().addDays(30),
                Is_Synced_To_WMP__c = false
            );
            vouchers.add(v);
        }
        insert vouchers;
    }

    private class MockSuccess implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            if (req.getEndpoint().contains('token')) {
                res.setBody('{"access_token":"mock_token","expires_in":7200}');
            } else {
                res.setBody('{"code":0,"msg":"success"}');
            }
            return res;
        }
    }

    @IsTest
    static void testBatchSuccess() {
        Set<Id> ids = new Map<Id, Voucher>([SELECT Id FROM Voucher WHERE Is_Synced_To_WMP__c = false]).keySet();
        Test.setMock(HttpCalloutMock.class, new MockSuccess());

        VoucherRetryBatch batch = new VoucherRetryBatch(ids, 1);

        Test.startTest();
        Database.executeBatch(batch);
        Test.stopTest();

        List<Voucher> updated = [SELECT Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(true, v.Is_Synced_To_WMP__c);
        }
    }

    @IsTest
    static void testBatchEmptyScope() {
        Set<Id> emptyIds = new Set<Id>();
        VoucherRetryBatch batch = new VoucherRetryBatch(emptyIds, 0);

        Test.startTest();
        Database.executeBatch(batch);
        Test.stopTest();
    }

    @IsTest
    static void testBatchWithAttempt() {
        Set<Id> ids = new Map<Id, Voucher>([SELECT Id FROM Voucher WHERE Is_Synced_To_WMP__c = false]).keySet();
        Test.setMock(HttpCalloutMock.class, new MockSuccess());

        VoucherRetryBatch batch = new VoucherRetryBatch(ids, 2);

        Test.startTest();
        Database.executeBatch(batch);
        Test.stopTest();

        List<Voucher> updated = [SELECT Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(true, v.Is_Synced_To_WMP__c);
        }
    }
}
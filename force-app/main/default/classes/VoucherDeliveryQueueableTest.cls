@IsTest
private class VoucherDeliveryQueueableTest {

    @TestSetup
    static void setup() {
        System_Parameter__mdt param = new System_Parameter__mdt(
            DeveloperName = 'Default',
            WMP_Release_Date__c = Date.newInstance(2026, 7, 15)
        );
    }

    private static Map<String, Object> createTestData() {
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

        return new Map<String, Object>{
            'member' => member,
            'def' => def,
            'vouchers' => vouchers,
            'contact' => con,
            'account' => acc
        };
    }

    private class MockHttpSuccess implements HttpCalloutMock {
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

    private class MockHttpTokenFail implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            if (req.getEndpoint().contains('token')) {
                res.setStatusCode(401);
                res.setBody('{"error":"invalid_client"}');
            } else {
                res.setStatusCode(200);
                res.setBody('{"code":0,"msg":"success"}');
            }
            return res;
        }
    }

    private class MockHttpNotifyFail implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            if (req.getEndpoint().contains('token')) {
                res.setStatusCode(200);
                res.setBody('{"access_token":"mock_token","expires_in":7200}');
            } else {
                res.setStatusCode(500);
                res.setBody('{"error":"internal_error"}');
            }
            return res;
        }
    }

    @IsTest
    static void testSuccess() {
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccess());
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        Test.startTest();
        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(ids, 0);
        System.enqueueJob(job);
        Test.stopTest();

        List<Voucher> updated = [SELECT Id, Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(true, v.Is_Synced_To_WMP__c);
        }
    }

    @IsTest
    static void testPartialFailureRetry() {
    }

    @IsTest
    static void testAllNotifyFailureRetry() {
        Test.setMock(HttpCalloutMock.class, new MockHttpNotifyFail());
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        Test.startTest();
        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(ids, 0);
        System.enqueueJob(job);
        Test.stopTest();

        List<Voucher> updated = [SELECT Id, Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(false, v.Is_Synced_To_WMP__c);
        }
    }

    @IsTest
    static void testTokenFailureRetry() {
        Test.setMock(HttpCalloutMock.class, new MockHttpTokenFail());
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        Test.startTest();
        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(ids, 0);
        System.enqueueJob(job);
        Test.stopTest();

        List<Voucher> updated = [SELECT Id, Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(false, v.Is_Synced_To_WMP__c);
        }
    }

    @IsTest
    static void testMaxAttemptsSendEmail() {
        Test.setMock(HttpCalloutMock.class, new MockHttpNotifyFail());
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        Test.startTest();
        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(ids, 2);
        System.enqueueJob(job);
        Test.stopTest();

        List<Voucher> updated = [SELECT Id, Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(false, v.Is_Synced_To_WMP__c);
        }
    }

    @IsTest
    static void testEmptyVouchers() {
        Account acc = new Account(Name = 'Test');
        insert acc;
        Contact con = new Contact(LastName = 'Test', AccountId = acc.Id, MobilePhone = '13800138000');
        insert con;
        LoyaltyProgram prog = new LoyaltyProgram(Name = 'Test');
        insert prog;
        LoyaltyProgramMember member = new LoyaltyProgramMember(MembershipNumber = 'WB000001', ContactId = con.Id, ProgramId = prog.Id, EnrollmentDate = System.today());
        insert member;
        VoucherDefinition def = new VoucherDefinition(ExpirationDate = System.today().addYears(1),ExpirationType = 'FixedDate',Name = 'Def', Type = 'FixedValue', FaceValue = 1, EffectiveDate = system.today());
        insert def;
        Voucher v = new Voucher(Status = 'Issued', VoucherDefinitionId = def.Id, LoyaltyProgramMemberId = member.Id,
                                ContactId = con.Id, AccountId = acc.Id, Is_Synced_To_WMP__c = true,EffectiveDate = system.today());
        insert v;

        Set<Id> ids = new Set<Id>{v.Id};
        Test.startTest();
        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(ids, 0);
        System.enqueueJob(job);
        Test.stopTest();

        Voucher updated = [SELECT Is_Synced_To_WMP__c FROM Voucher WHERE Id = :v.Id];
        System.assertEquals(true, updated.Is_Synced_To_WMP__c);
    }

    @IsTest
    static void testScheduleRetry() {
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        VoucherDeliveryQueueable job = new VoucherDeliveryQueueable(new Set<Id>(), 0);
        Test.startTest();
        try {
            job.scheduleRetry(ids, 1);
        } catch (Exception e) {
            System.debug('Schedule exception: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void testDelayedRetryScheduler() {
        Map<String, Object> data = createTestData();
        List<Voucher> vouchers = (List<Voucher>) data.get('vouchers');
        Set<Id> ids = new Map<Id, Voucher>(vouchers).keySet();

        VoucherDeliveryQueueable.DelayedRetryScheduler scheduler = new VoucherDeliveryQueueable.DelayedRetryScheduler(ids, 1);
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccess());
        scheduler.execute(null);
        Test.stopTest();

        List<Voucher> updated = [SELECT Is_Synced_To_WMP__c FROM Voucher WHERE Id IN :ids];
        for (Voucher v : updated) {
            System.assertEquals(true, v.Is_Synced_To_WMP__c);
        }
    }
}
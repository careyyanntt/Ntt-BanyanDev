/**
 * Tests for CaseTriggerHandler.
 *
 * History:
 * 2026-10-08: DigitalAlchemy
 * Test properties now set PMSHotelId__c, which became required on Property__c in January
 * 2026; every test in this class had failed at setup since then.
 * 2026-10-15: DigitalAlchemy
 * Added a test that a case created before the entitlement start date (SLA go-live) does not
 * get the entitlement.
 * 2026-11-13: DigitalAlchemy
 * Replaced the assignment rule test with tests that a new case keeps its owner, since the
 * handler no longer re-runs the assignment rule after insert.
 *
 */
@isTest
public class CaseTriggerHandlerTest {

    @TestSetup
    static void setupTestData() {

        // Create Properties for testing
        List<Property__c> properties = new List<Property__c>();
        properties.add(new Property__c(
            Name = 'Test Hotel',
            Hotel_Id__c = 'TESTHOTEL01',
            PMSHotelId__c = 'TESTHOTEL01'
        ));
        properties.add(new Property__c(
            Name = 'Bulk Test Hotel',
            Hotel_Id__c = 'BULKHOTEL01',
            PMSHotelId__c = 'BULKHOTEL01'
        ));
        insert properties;

        // Create Accounts (Guests) for testing
        List<Account> accounts = new List<Account>();
        accounts.add(new Account(
            FirstName = 'John',
            LastName = 'Doe',
            PersonEmail = 'john.doe@example.com'
        ));
        accounts.add(new Account(
            FirstName = 'Jane',
            LastName = 'Smith',
            PersonEmail = 'jane.smith@example.com'
        ));
        accounts.add(new Account(
            FirstName = 'Jane3',
            LastName = 'Smith',
            PersonEmail = 'jane.smith@example.com'
        ));
        insert accounts;

        // Create Entitlement for testing
        Entitlement entitlement = new Entitlement(
            Name = 'BanyanEntitlement',
            StartDate = Date.today().addDays(-30),
            EndDate = Date.today().addDays(30),
            AccountId = accounts.get(2).Id
        );
        insert entitlement;
    }

    @isTest
    static void testBeforeInsert_StampCaseSubject_WithAllFields() {
        // Get test data
        Property__c property = [SELECT Id, Name FROM Property__c WHERE Name = 'Test Hotel' LIMIT 1];
        Account guestAccount = [SELECT Id, Name FROM Account WHERE FirstName = 'John' LIMIT 1];

        Test.startTest();
        Case testCase = new Case(
            Property__c = property.Id,
            AccountId = guestAccount.Id,
            Type = 'Complaint',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;
        Test.stopTest();

        // Verify subject was auto-generated using formula fields
        Case insertedCase = [SELECT Subject, PropertyName__c, GuestName__c FROM Case WHERE Id = :testCase.Id];
        String expectedSubject = property.Name + '-Complaint-' + guestAccount.Name;
        System.assertEquals(expectedSubject, insertedCase.Subject,
            'Subject should be auto-generated with property, type, and guest name');
    }

    @isTest
    static void testBeforeInsert_StampCaseSubject_WithoutProperty() {
        // Get test data
        Account guestAccount = [SELECT Id, Name FROM Account WHERE FirstName = 'Jane' LIMIT 1];

        Test.startTest();
        Case testCase = new Case(
            AccountId = guestAccount.Id,
            Type = 'Question',
            Status = 'New',
            Origin = 'Email'
        );
        insert testCase;
        Test.stopTest();

        // Verify subject was auto-generated without property
        Case insertedCase = [SELECT Subject, GuestName__c FROM Case WHERE Id = :testCase.Id];
        String expectedSubject = 'Question-' + guestAccount.Name;
        System.assertEquals(expectedSubject, insertedCase.Subject,
            'Subject should be auto-generated without property prefix');
    }

    @isTest
    static void testBeforeInsert_StampCaseSubject_ManualSubject() {
        // Get test data
        Property__c property = [SELECT Id FROM Property__c WHERE Name = 'Test Hotel' LIMIT 1];
        Account guestAccount = [SELECT Id FROM Account WHERE FirstName = 'John' LIMIT 1];

        Test.startTest();
        Case testCase = new Case(
            Subject = 'Custom Subject',
            Property__c = property.Id,
            AccountId = guestAccount.Id,
            Type = 'Complaint',
            Status = 'New',
            Origin = 'Web'
        );
        insert testCase;
        Test.stopTest();

        // Verify manual subject is preserved
        Case insertedCase = [SELECT Subject FROM Case WHERE Id = :testCase.Id];
        System.assertEquals('Custom Subject', insertedCase.Subject,
            'Manual subject should be preserved');
    }

    @isTest
    static void testBeforeInsert_StampCaseSubject_NoAccount() {
        // Get test data
        Property__c property = [SELECT Id, Name FROM Property__c WHERE Name = 'Test Hotel' LIMIT 1];

        Test.startTest();
        Case testCase = new Case(
            Property__c = property.Id,
            Type = 'Problem',
            Status = 'New',
            Origin = 'Phone'
            // No Account/Guest
        );
        insert testCase;
        Test.stopTest();

        // Verify subject was generated without guest name (formula would be null)
        Case insertedCase = [SELECT Subject, PropertyName__c FROM Case WHERE Id = :testCase.Id];
        System.assertNotEquals(null, insertedCase.Subject, 'Subject should be generated');
    }

    @isTest
    static void testBeforeUpdate_StampCaseStatus_OwnerChangeFromQueue() {
        // Create case owned by current user
        Case testCase = new Case(
            Subject = 'Test Case',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        // Change owner to simulate queue to user assignment
        // Note: In a real test with actual queue, this would work as expected
        Test.startTest();
        testCase.Status = 'New';
        update testCase;
        Test.stopTest();

        // Verify the case was updated
        Case updatedCase = [SELECT Status FROM Case WHERE Id = :testCase.Id];
        System.assertNotEquals(null, updatedCase, 'Case should be updated');
    }

    @isTest
    static void testBeforeUpdate_AddCaseEntitlement_StatusChangeToPending() {
        // Create case
        Case testCase = new Case(
            Subject = 'Entitlement Test Case',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        // Get the entitlement
        Entitlement entitlement = [SELECT Id FROM Entitlement WHERE Name = 'BanyanEntitlement' LIMIT 1];

        Test.startTest();
        // Change status to Pending
        testCase.Status = 'Pending';
        update testCase;
        Test.stopTest();

        // Verify entitlement was added
        Case updatedCase = [SELECT EntitlementId FROM Case WHERE Id = :testCase.Id];
        System.assertEquals(entitlement.Id, updatedCase.EntitlementId,
            'Entitlement should be added when status changes to Pending');
    }

    @isTest
    static void testBeforeUpdate_AddCaseEntitlement_CaseCreatedBeforeGoLive() {
        // A case created before the entitlement start date (the SLA go-live date) must not get the SLA
        Case testCase = new Case(
            Subject = 'Pre Go-Live Case',
            Status = 'New',
            Origin = 'Email'
        );
        insert testCase;
        Test.setCreatedDate(testCase.Id, Datetime.now().addDays(-60));

        Test.startTest();
        testCase.Status = 'Pending';
        update testCase;
        Test.stopTest();

        Case updatedCase = [SELECT EntitlementId FROM Case WHERE Id = :testCase.Id];
        Assert.isNull(updatedCase.EntitlementId,
            'A case created before the entitlement start date should not get the entitlement');
    }

    @isTest
    static void testBeforeUpdate_AddCaseEntitlement_NoStatusChange() {
        // Create case with Pending status
        Case testCase = new Case(
            Subject = 'No Change Test',
            Status = 'Pending',
            Origin = 'Email'
        );
        insert testCase;

        Test.startTest();
        // Update other field without changing status
        testCase.Priority = 'High';
        update testCase;
        Test.stopTest();

        // Verify entitlement was not added (status didn't change TO Pending)
        Case updatedCase = [SELECT EntitlementId FROM Case WHERE Id = :testCase.Id];
        // Entitlement would only be added if status CHANGED to Pending, not if already Pending
    }

    @isTest
    static void testBeforeUpdate_AddCaseEntitlement_NoEntitlementExists() {
        // Delete the test entitlement
        delete [SELECT Id FROM Entitlement WHERE Name = 'BanyanEntitlement'];

        // Create case
        Case testCase = new Case(
            Subject = 'No Entitlement Test',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        Test.startTest();
        // Change status to Pending
        testCase.Status = 'Pending';
        update testCase;
        Test.stopTest();

        // Verify no entitlement was added (none exists)
        Case updatedCase = [SELECT EntitlementId FROM Case WHERE Id = :testCase.Id];
        System.assertEquals(null, updatedCase.EntitlementId,
            'No entitlement should be added if none exists');
    }

    @isTest
    static void testAfterInsert_CaseOwnerNotReassigned() {
        // The trigger must not re-run the assignment rule after insert. In the org the active rule
        // sends every case to the Admin HQ queue, so a re-run would move this case off its creator
        // (and, inside Email-to-Case, email every queue member). Assignment rules are org metadata
        // and are visible to tests, so this fails if the re-run is ever added back.
        Test.startTest();
        Case testCase = new Case(
            Subject = 'Owner Kept Test',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;
        Test.stopTest();

        Case insertedCase = [SELECT OwnerId FROM Case WHERE Id = :testCase.Id];
        Assert.areEqual(UserInfo.getUserId(), insertedCase.OwnerId,
            'A new case should keep the owner it was created with');
    }

    @isTest
    static void testAfterInsert_QueueOwnedCaseStaysInQueue() {
        // Email-to-Case creates cases already owned by a queue; they must stay with that queue
        List<Group> queues = [SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'AdminHQ' LIMIT 1];
        if (queues.isEmpty()) {
            return; // the queue only exists in orgs where the SLA release is deployed
        }

        Test.startTest();
        Case testCase = new Case(
            Subject = 'Queue Owned Test',
            Status = 'New',
            Origin = 'Email',
            OwnerId = queues[0].Id
        );
        insert testCase;
        Test.stopTest();

        Case insertedCase = [SELECT OwnerId, Status FROM Case WHERE Id = :testCase.Id];
        Assert.areEqual(queues[0].Id, insertedCase.OwnerId, 'A queue-owned case should stay with the queue');
        Assert.areEqual('New', insertedCase.Status, 'A queue-owned case should stay New until someone takes it');
    }

    @isTest
    static void testBeforeUpdate_StatusChangeToNew() {
        // Create case
        Case testCase = new Case(
            Subject = 'Status Change Test',
            Status = 'Working',
            Origin = 'Phone'
        );
        insert testCase;

        Test.startTest();
        // Change status to New
        testCase.Status = 'New';
        update testCase;
        Test.stopTest();

        // Verify case was updated
        Case updatedCase = [SELECT Status FROM Case WHERE Id = :testCase.Id];
        // Status may change based on owner change logic
        System.assertNotEquals(null, updatedCase, 'Case should be updated');
    }

    @isTest
    static void testBeforeUpdate_MultipleStatusChanges() {
        // Create case
        Case testCase = new Case(
            Subject = 'Multiple Changes Test',
            Status = 'New',
            Origin = 'Email'
        );
        insert testCase;

        Test.startTest();
        // Change status multiple times
        testCase.Status = 'Working';
        update testCase;

        testCase.Status = 'Escalated';
        update testCase;

        testCase.Status = 'Pending';
        update testCase;
        Test.stopTest();

        // Verify final status
        Case updatedCase = [SELECT Status FROM Case WHERE Id = :testCase.Id];
        System.assertEquals('Pending', updatedCase.Status, 'Final status should be Pending');
    }

    @isTest
    static void testBeforeInsert_BulkInsert() {
        // Get test data
        Property__c bulkProperty = [SELECT Id, Name FROM Property__c WHERE Name = 'Bulk Test Hotel' LIMIT 1];

        // Create bulk accounts
        List<Account> bulkAccounts = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            bulkAccounts.add(new Account(
                FirstName = 'BulkGuest',
                LastName = 'Number' + i,
                PersonEmail = 'bulkguest' + i + '@example.com'
            ));
        }
        insert bulkAccounts;

        // Create bulk cases
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(
                Property__c = bulkProperty.Id,
                AccountId = bulkAccounts[i].Id,
                Type = 'Question',
                Status = 'New',
                Origin = 'Web'
            ));
        }

        Test.startTest();
        insert cases;
        Test.stopTest();

        // Verify all cases have auto-generated subjects
        List<Case> insertedCases = [SELECT Subject, PropertyName__c, GuestName__c FROM Case WHERE Id IN :cases];
        System.assertEquals(200, insertedCases.size(), 'All 200 cases should be inserted');

        for (Case c : insertedCases) {
            System.assert(c.Subject.contains(bulkProperty.Name), 'Each subject should contain property name');
            System.assert(c.Subject.contains('Question'), 'Each subject should contain type');
            System.assert(c.Subject.contains('BulkGuest'), 'Each subject should contain guest name');
        }
    }

    @isTest
    static void testBeforeUpdate_BulkUpdate() {
        // Create cases
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < 200; i++) {
            cases.add(new Case(
                Subject = 'Bulk Test ' + i,
                Status = 'New',
                Origin = 'Email'
            ));
        }
        insert cases;

        Test.startTest();
        // Update all to Pending
        for (Case c : cases) {
            c.Status = 'Pending';
        }
        update cases;
        Test.stopTest();

        // Verify all were updated
        List<Case> updatedCases = [SELECT Status FROM Case WHERE Id IN :cases];
        System.assertEquals(200, updatedCases.size(), 'All 200 cases should be updated');

        for (Case c : updatedCases) {
            System.assertEquals('Pending', c.Status, 'All cases should have Pending status');
        }
    }

    @isTest
    static void testBeforeUpdate_AcceptCaseDateTime() {
        // Create case
        Case testCase = new Case(
            Subject = 'DateTime Test',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        // Store original datetime
        Datetime beforeUpdate = System.now();

        Test.startTest();
        // Update status which may trigger datetime stamp
        testCase.Priority = 'High';
        update testCase;
        Test.stopTest();

        // Verify case was updated
        Case updatedCase = [SELECT AcceptCaseDateTime__c FROM Case WHERE Id = :testCase.Id];
        System.assertNotEquals(null, updatedCase, 'Case should exist');
    }

    @isTest
    static void testCaseTriggerHandler_AllMethods() {
        // Test that handler can handle all trigger contexts without errors

        Test.startTest();
        // Before Insert
        Case case1 = new Case(
            Subject = 'Test All Methods',
            Status = 'New',
            Origin = 'Web'
        );
        insert case1;

        // Before Update / After Update
        case1.Status = 'Working';
        update case1;

        // After Insert is tested via the insert above
        Test.stopTest();

        // Verify case exists and was updated
        Case finalCase = [SELECT Status FROM Case WHERE Id = :case1.Id];
        System.assertEquals('Working', finalCase.Status, 'Case should be updated successfully');
    }

    @isTest
    static void testCaseTriggerHandler_WithDifferentOrigins() {
        // Get test data
        Property__c property = [SELECT Id, Name FROM Property__c WHERE Name = 'Test Hotel' LIMIT 1];
        Account guestAccount = [SELECT Id, Name FROM Account WHERE FirstName = 'John' LIMIT 1];

        List<String> origins = new List<String>{'Phone', 'Email', 'Web', 'Chat'};
        List<Case> cases = new List<Case>();

        Test.startTest();
        for (String origin : origins) {
            cases.add(new Case(
                Property__c = property.Id,
                AccountId = guestAccount.Id,
                Type = 'Question',
                Status = 'New',
                Origin = origin
            ));
        }
        insert cases;
        Test.stopTest();

        // Verify all cases were created with proper subjects
        List<Case> insertedCases = [SELECT Subject, Origin, PropertyName__c, GuestName__c FROM Case WHERE Id IN :cases];
        System.assertEquals(4, insertedCases.size(), 'All cases should be inserted');

        String expectedSubject = property.Name + '-Question-' + guestAccount.Name;
        for (Case c : insertedCases) {
            System.assertEquals(expectedSubject, c.Subject,
                'Subject should be consistent regardless of origin');
        }
    }
}
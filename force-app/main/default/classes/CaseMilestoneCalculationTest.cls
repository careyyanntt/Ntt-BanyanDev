/**
 * Tests for CaseMilestoneCalculation, the legacy SLA-minutes calculator kept until the
 * cleanup release retires it.
 *
 * History:
 * 2026-10-08: DigitalAlchemy
 * Reservation and Website Support configs keyed on Critical: the Case Priority flow now
 * derives Critical for those Types on insert, overriding the High set in test data, so the
 * old High keys never matched (Website Support failed; Reservation passed only because its
 * expected value equalled the 60-minute fallback).
 * 2026-10-12: DigitalAlchemy
 * Reservation and Website Support configs keyed on High again: BG removed the Critical
 * priority and the Case Priority flow now derives High for those Types.
 *
 */
@isTest
public class CaseMilestoneCalculationTest {

    /**
     * Based on actual Case Type and SubType__c picklist values:
     *
     * Case Types: Internal Request, Member Program, Reservation, Dining/Retail/Spa,
     *             Corporate Enquiries, Website Support, Feedback and Others
     *
     * SubTypes are controlled by Type (dependent picklist)
     */
    @TestSetup
    static void setupTestData() {
        // Create CaseSLAConfig records for testing using actual Case Type and SubType values
        List<CaseSLAConfig__c> slaConfigs = new List<CaseSLAConfig__c>();

        // Config for Type: Feedback and Others, SubType: Service Complaint, Priority: High
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Feedback and Others_Service Complaint_High',
            SLAMinutes__c = 120 // 2 hours
        ));

        // Config for Type: Member Program, SubType: Join withBanyan, Priority: Medium
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Member Program_Join withBanyan_Medium',
            SLAMinutes__c = 240 // 4 hours
        ));

        // Config for Type: Reservation, SubType: Make a Reservation, Priority: High
        // (the Case Priority flow derives High for Reservation)
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Reservation_Make a Reservation_High',
            SLAMinutes__c = 60 // 1 hour
        ));

        // Config for Type: Corporate Enquiries, SubType: MICE, Priority: Low
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Corporate Enquiries_MICE_Low',
            SLAMinutes__c = 480 // 8 hours
        ));

        // Config for Type: Dining/Retail/Spa, SubType: Restaurant Booking, Priority: Medium
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Dining/Retail/Spa_Restaurant Booking_Medium',
            SLAMinutes__c = 180 // 3 hours
        ));

        // Config for Type: Website Support, SubType: Website Error, Priority: High
        // (the Case Priority flow derives High for Website Support)
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Website Support_Website Error_High',
            SLAMinutes__c = 90 // 1.5 hours
        ));

        // Config for Type: Internal Request, SubType: Merge Guest Profile, Priority: Medium
        slaConfigs.add(new CaseSLAConfig__c(
            Key__c = 'Internal Request_Merge Guest Profile_Medium',
            SLAMinutes__c = 360 // 6 hours
        ));

        insert slaConfigs;
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_ServiceComplaint() {
        // Create case with Service Complaint
        Case testCase = new Case(
            Subject = 'Service Complaint Case',
            Type = 'Feedback and Others',
            SubType__c = 'Service Complaint',
            Priority = 'High',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType001');
        Test.stopTest();

        // Should return 120 minutes from SLA config
        System.assertEquals(120, minutes, 'Should return 120 minutes for Feedback and Others_Service Complaint_High');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_MemberProgram() {
        // Create case with Member Program
        Case testCase = new Case(
            Subject = 'Member Enrollment Case',
            Type = 'Member Program',
            SubType__c = 'Join withBanyan',
            Priority = 'Medium',
            Status = 'New',
            Origin = 'Email'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType002');
        Test.stopTest();

        // Should return 240 minutes from SLA config
        System.assertEquals(240, minutes, 'Should return 240 minutes for Member Program_Join withBanyan_Medium');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_Reservation() {
        // Create case with Reservation
        Case testCase = new Case(
            Subject = 'Reservation Request Case',
            Type = 'Reservation',
            SubType__c = 'Make a Reservation',
            Priority = 'High',
            Status = 'New',
            Origin = 'Web'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType003');
        Test.stopTest();

        // Should return 60 minutes from SLA config
        System.assertEquals(60, minutes, 'Should return 60 minutes for Reservation_Make a Reservation_High');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_CorporateEnquiries() {
        // Create case with Corporate Enquiries
        Case testCase = new Case(
            Subject = 'MICE Enquiry Case',
            Type = 'Corporate Enquiries',
            SubType__c = 'MICE',
            Priority = 'Low',
            Status = 'New',
            Origin = 'Email'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType004');
        Test.stopTest();

        // Should return 480 minutes from SLA config
        System.assertEquals(480, minutes, 'Should return 480 minutes for Corporate Enquiries_MICE_Low');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_DiningRetailSpa() {
        // Create case with Dining/Retail/Spa
        Case testCase = new Case(
            Subject = 'Restaurant Booking Case',
            Type = 'Dining/Retail/Spa',
            SubType__c = 'Restaurant Booking',
            Priority = 'Medium',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType005');
        Test.stopTest();

        // Should return 180 minutes from SLA config
        System.assertEquals(180, minutes, 'Should return 180 minutes for Dining/Retail/Spa_Restaurant Booking_Medium');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_WebsiteSupport() {
        // Create case with Website Support
        Case testCase = new Case(
            Subject = 'Website Error Case',
            Type = 'Website Support',
            SubType__c = 'Website Error',
            Priority = 'High',
            Status = 'New',
            Origin = 'Web'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType006');
        Test.stopTest();

        // Should return 90 minutes from SLA config
        Assert.areEqual(90, minutes, 'Should return 90 minutes for Website Support_Website Error_High');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_InternalRequest() {
        // Create case with Internal Request
        Case testCase = new Case(
            Subject = 'Merge Guest Profile Case',
            Type = 'Internal Request',
            SubType__c = 'Merge Guest Profile',
            Priority = 'Medium',
            Status = 'New',
            Origin = 'Web'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType007');
        Test.stopTest();

        // Should return 360 minutes from SLA config
        System.assertEquals(360, minutes, 'Should return 360 minutes for Internal Request_Merge Guest Profile_Medium');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_NoMatchingConfig() {
        // Create case without matching SLA config
        Case testCase = new Case(
            Subject = 'Case Without Config',
            Type = 'Feedback and Others',
            SubType__c = 'General Enquiry',
            Priority = 'Low',
            Status = 'New',
            Origin = 'Chat'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType008');
        Test.stopTest();

        // Should return default 60 minutes (1 hour)
        System.assertEquals(60, minutes, 'Should return default 60 minutes when no config found');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_DefaultValue() {
        // Create case without SLA config
        Case newCase = new Case(
            Subject = 'No Config Case',
            Type = 'Member Program',
            SubType__c = 'Profile Update',
            Priority = 'Low',
            Status = 'New',
            Origin = 'Phone'
        );
        insert newCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(newCase.Id, 'MilestoneType009');
        Test.stopTest();

        // Should return default value of MINUTES_IN_HOUR * 1 = 60
        System.assertEquals(CaseMilestoneCalculation.MINUTES_IN_HOUR, minutes,
            'Should return default MINUTES_IN_HOUR when no config exists');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_KeyFormat() {
        // Test that the key is formatted correctly with spaces
        Case testCase = new Case(
            Subject = 'Key Format Test',
            Type = 'Feedback and Others',
            SubType__c = 'Service Complaint',
            Priority = 'High',
            Status = 'New',
            Origin = 'Phone'
        );
        insert testCase;

        // Expected key format: Type_SubType_Priority (with spaces in values)
        String expectedKey = 'Feedback and Others_Service Complaint_High';

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(testCase.Id, 'MilestoneType010');
        Test.stopTest();

        // Verify the correct config was found by checking the returned minutes
        System.assertEquals(120, minutes, 'Key format should match with spaces in Type and SubType values');
    }

    @isTest
    static void testConstant_MinutesInHour() {
        Test.startTest();
        Integer minutesInHour = CaseMilestoneCalculation.MINUTES_IN_HOUR;
        Test.stopTest();

        System.assertEquals(60, minutesInHour, 'MINUTES_IN_HOUR constant should be 60');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_DifferentMilestoneTypes() {
        // Test that milestoneTypeId doesn't affect the calculation
        Case testCase = new Case(
            Subject = 'Milestone Type Test',
            Type = 'Reservation',
            SubType__c = 'Make a Reservation',
            Priority = 'High',
            Status = 'New',
            Origin = 'Web'
        );
        insert testCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes1 = calculator.calculateMilestoneTriggerTime(testCase.Id, 'Type1');
        Integer minutes2 = calculator.calculateMilestoneTriggerTime(testCase.Id, 'Type2');
        Integer minutes3 = calculator.calculateMilestoneTriggerTime(testCase.Id, 'Type3');
        Test.stopTest();

        // All should return same value as milestoneTypeId is not used in logic
        System.assertEquals(minutes1, minutes2, 'Milestone type should not affect calculation');
        System.assertEquals(minutes2, minutes3, 'Milestone type should not affect calculation');
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_BulkCases() {
        // Create bulk cases with various configurations
        List<Case> bulkCases = new List<Case>();
        for (Integer i = 0; i < 10; i++) {
            bulkCases.add(new Case(
                Subject = 'Bulk Case ' + i,
                Type = 'Reservation',
                SubType__c = 'Make a Reservation',
                Priority = 'High',
                Status = 'New',
                Origin = 'Web'
            ));
        }
        insert bulkCases;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        // Calculate for all bulk cases
        for (Case c : bulkCases) {
            Integer minutes = calculator.calculateMilestoneTriggerTime(c.Id, 'BulkType');
            System.assertEquals(60, minutes, 'All bulk cases should return 60 minutes');
        }
        Test.stopTest();
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_MultipleSubTypes() {
        // Test different subtypes under Reservation
        List<Case> cases = new List<Case>();

        cases.add(new Case(
            Subject = 'Change Reservation',
            Type = 'Reservation',
            SubType__c = 'Change/Cancel Reservation',
            Priority = 'Medium',
            Status = 'New',
            Origin = 'Phone'
        ));

        cases.add(new Case(
            Subject = 'Special Request',
            Type = 'Reservation',
            SubType__c = 'Special Requests',
            Priority = 'Low',
            Status = 'New',
            Origin = 'Email'
        ));

        cases.add(new Case(
            Subject = 'Payment Issue',
            Type = 'Reservation',
            SubType__c = 'Payment',
            Priority = 'High',
            Status = 'New',
            Origin = 'Web'
        ));

        insert cases;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        // All should return default 60 minutes as no specific config exists
        for (Case c : cases) {
            Integer minutes = calculator.calculateMilestoneTriggerTime(c.Id, 'SubTypeTest');
            System.assertEquals(60, minutes, 'Should return default 60 minutes for unconfigured combinations');
        }
        Test.stopTest();
    }

    @isTest
    static void testCalculateMilestoneTriggerTime_ZeroSLAMinutes() {
        // Create SLA config with zero value
        CaseSLAConfig__c zeroConfig = new CaseSLAConfig__c(
            Key__c = 'Feedback and Others_Compliment_Low',
            SLAMinutes__c = 0
        );
        insert zeroConfig;

        Case zeroCase = new Case(
            Subject = 'Zero SLA Case',
            Type = 'Feedback and Others',
            SubType__c = 'Compliment',
            Priority = 'Low',
            Status = 'New',
            Origin = 'Email'
        );
        insert zeroCase;

        CaseMilestoneCalculation calculator = new CaseMilestoneCalculation();

        Test.startTest();
        Integer minutes = calculator.calculateMilestoneTriggerTime(zeroCase.Id, 'ZeroType');
        Test.stopTest();

        // Should return 0 if configured
        System.assertEquals(0, minutes, 'Should return 0 if SLA config is 0');
    }
}
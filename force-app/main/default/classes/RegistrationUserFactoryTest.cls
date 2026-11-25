/**
 * History:
 * 2026-08-14: DigitalAlchemy
 * New tests for extractRegisterSource's blank/missing-attribute default to 'Member Portal'
 * (LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL).
 */
@isTest
private class RegistrationUserFactoryTest {
    @isTest static void testBuildUser_withFullData() {
        // Prepare userData with full fields via JSON.deserialize workaround (Auth.UserData has no public ctor)
        String jsonUd = '{"firstName":"Jane","lastName":"Doe","email":"jane.doe@example.com","attributeMap":{"phone":"09170001111","RegisterProperty__c":"Prop-1","RegisterSource__c":"Web","username":"jane.doe@social-sign-on.com","full_name":"Jane Doe"}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd, Auth.UserData.class);
        
        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
        
        Test.startTest();
        RegistrationUserFactory factory = new RegistrationUserFactory();
        User built = factory.buildUser(profileId, ud, null);
        Test.stopTest();
        
        System.assertEquals(profileId, built.ProfileId);
        System.assertEquals('Jane', built.FirstName);
        System.assertEquals('Doe', built.LastName);
        System.assertEquals('jane.doe@example.com', built.Email);
        System.assertEquals('09170001111', built.MobilePhone);
        System.assertEquals('jane.doe@social-sign-on.com', built.Username);
        System.assertEquals('Jane', built.Alias); // Alias generation from first name within 8 chars
        System.assertEquals('Web', built.RegisterSource__c);
        System.assertEquals('Prop-1', built.RegisterProperty__c);
    }
    
    @isTest static void testBuildUser_defaultsAndUsernameGeneration() {
        // userData with missing names and no username attribute (use JSON.deserialize workaround)
        String jsonUd2 = '{"firstName":"","lastName":"","email":"","attributeMap":{"name":"SingleName"}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd2, Auth.UserData.class);
        
        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
        
        Test.startTest();
        RegistrationUserFactory factory = new RegistrationUserFactory();
        User built = factory.buildUser(profileId, ud, null);
        Test.stopTest();
        
        // Defaults applied
        System.assertEquals('change-me', built.FirstName);
        System.assertEquals('change-me', built.LastName);
        // Username should be generated and contain the domain
        System.assert(built.Username.contains('@social-sign-on.com'));
        // Alias derived from default firstName and trimmed to <=8
        System.assert(built.Alias.length() <= 8);
    }

    @isTest static void testBuildUser_blankRegisterSourceDefaultsToMemberPortal() {
        // Confirmed live in PROD (IntegrationLog__c a03RA00001jf7ZOYAY): the Member Portal login
        // page sends RegisterSource__c as an empty string rather than omitting it.
        String jsonUd = '{"firstName":"Louis","lastName":"Stephan","email":"louis@example.com","attributeMap":{"RegisterSource__c":"","RegisterProperty__c":""}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd, Auth.UserData.class);

        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;

        Test.startTest();
        RegistrationUserFactory factory = new RegistrationUserFactory();
        User built = factory.buildUser(profileId, ud, null);
        Test.stopTest();

        Assert.areEqual(
            LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL,
            built.RegisterSource__c,
            'Blank RegisterSource__c attribute should default to Member Portal'
        );
    }

    @isTest static void testBuildUser_missingRegisterSourceDefaultsToMemberPortal() {
        // No RegisterSource__c key at all in attributeMap (not even blank).
        String jsonUd = '{"firstName":"Ana","lastName":"Cruz","email":"ana@example.com","attributeMap":{"phone":"09170002222"}}';
        Auth.UserData ud = (Auth.UserData) JSON.deserialize(jsonUd, Auth.UserData.class);

        Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;

        Test.startTest();
        RegistrationUserFactory factory = new RegistrationUserFactory();
        User built = factory.buildUser(profileId, ud, null);
        Test.stopTest();

        Assert.areEqual(
            LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL,
            built.RegisterSource__c,
            'Missing RegisterSource__c attribute should default to Member Portal'
        );
    }
}
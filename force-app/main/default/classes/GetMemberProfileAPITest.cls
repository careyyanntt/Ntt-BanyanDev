/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-24:  DigitalAlchemy                  TestClass 
 *   
 *   
 */
@isTest 
private class GetMemberProfileAPITest {

    @TestSetup
    static void makeData(){
        Account acc = new Account(
            
            FirstName = 'Test',
            LastName = 'Member Account',
            AlternativeFirstName__c = 'Test001',
            AlternativeLastName__c = 'User001',
            AlternateName__c = 'Test001User001',
            PersonTitle = 'testTitle',
            Gender__pc = 'Male',
            Birthdate__pc = Date.newInstance(1990, 1, 1),
            PreferredName__pc = 'Test002',
            PersonEmail = 'test@example.com',
            PersonMobilePhone = '13800138000',
            Country__c = 'CN',
            State_Province_Code__c = 'NJ',
            City__c = 'Nanjing',
            Zip_Code__c = '100000',
            Address_1__c = 'TestAddress1',
            Address_2__c = 'TestAddress2',
            Spend_Amount__c = 1000.00,
            Number_of_Stays__c = 4,
            Stay_Interests__c = 'cul_wine;fit_well',
            Destination_Types__c = 'Nature'
        );
        insert acc;

        Contact con = [SELECT Id FROM Contact WHERE AccountId = : acc.Id LIMIT 1];
        

        LoyaltyProgram lylPro = new LoyaltyProgram(
            Name = 'TestProgram',
            Status = 'Active'
        );
        insert lylPro;

        LoyaltyProgramMember ltyMem = new LoyaltyProgramMember(
            ContactId = con.Id,
            MemberType = 'Individual',
            MembershipNumber = 'MEM20260624001',
            MemberStatus = 'Active',
            EnrollmentDate = Date.today(),
            ProgramId = lylPro.Id
        );
        insert ltyMem; 

    }

    @isTest 
    static void testQueryMember_MissingParameter() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/profile';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetMemberProfileAPI.queryMember();
        Test.stopTest();  
        
        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('required_parameter_missing', error.get('code'), 'error code should be required_parameter_missing');
    }

    @isTest
    static void testQueryMember_NoMemberFound() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/profile';
        req.httpMethod = 'GET';
        req.params.put('accountId', '001000000000000AAA');
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetMemberProfileAPI.queryMember();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('no_member_found', error.get('code'), 'error code should be no_member_found');
    }


    
    @isTest
    static void testQueryMember_Success() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Member Account' LIMIT 1];
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/profile';
        req.httpMethod = 'GET';
        req.params.put('accountId', acc.Id);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetMemberProfileAPI.queryMember();
        Test.stopTest();

        Map<String, Object> result = (Map<String, Object>)JSON.deserializeUntyped(res.responseBody.toString());
        Map<String, Object> member = (Map<String, Object>)result.get('member');

        System.assertEquals(200, res.statusCode);
        System.assertEquals('success', result.get('status'));
        System.assertEquals((String) acc.Id, (String) result.get('accountId'));
        System.assertEquals('MEM20260624001', member.get('MembershipNumber'));
        System.assertEquals('Active', member.get('MemberStatus'));
        System.assertEquals(Date.today(), Date.valueOf((String)member.get('EnrollmentDate')));
        System.assertEquals('Test', member.get('FirstName'));
        System.assertEquals('Member Account', member.get('LastName'));
        System.assertEquals('Test001', member.get('AlternativeFirstName__c'));
        System.assertEquals('User001', member.get('AlternativeLastName__c'));
        System.assertEquals('Test001User001', member.get('AlternateName__c'));
        System.assertEquals('testTitle', member.get('Title'));
        System.assertEquals('Male', member.get('Gender__pc'));
        System.assertEquals(Date.newInstance(1990, 1, 1), Date.valueOf((String)member.get('Birthdate__pc')));
        System.assertEquals('Test002', member.get('PreferredName__pc'));
        System.assertEquals('test@example.com', member.get('Email'));
        System.assertEquals('13800138000', member.get('PersonMobilePhone'));
        System.assertEquals('CN', member.get('Country__c'));
        System.assertEquals('NJ', member.get('State_Province_Code__c'));
        System.assertEquals('Nanjing', member.get('City__c'));
        System.assertEquals('100000', member.get('Zip_Code__c'));
        System.assertEquals('TestAddress1', member.get('Address_1__c'));
        System.assertEquals('TestAddress2', member.get('Address_2__c'));
        System.assertEquals(1000.00, member.get('Spend_Amount__c'));
        System.assertEquals(4, member.get('Number_of_Stays__c'));
        System.assertEquals('cul_wine;fit_well', member.get('Stay_Interests__c'));
        System.assertEquals('nature', member.get('Destination_Types__c'));

    }

}
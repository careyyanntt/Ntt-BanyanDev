@isTest
public class ChartSelectorTest {
    public class ChartSelectorMock implements ChartSelector.IChartSelector{
        public List<AggregateResult> selectEnrollmentByPropertyId(String hotelId, Integer scopeYear){
            return new List<AggregateResult>();
        }
        public List<AggregateResult> selectTierChangeByProperty(String hotelId, Integer scopeYear){
            return new List<AggregateResult>();
        }
    }
    @isTest
    static void selectEnrollmentByPropertyId(){
        ChartSelector.selectEnrollmentByPropertyId('', 2024);

        ChartSelector.setInstance(new ChartSelectorMock());
        ChartSelector.selectEnrollmentByPropertyId('', 2024);
    }
    @isTest
    static void selectTierChangeByProperty(){
        ChartSelector.selectTierChangeByProperty('', 2024);

        ChartSelector.setInstance(new ChartSelectorMock());
        ChartSelector.selectTierChangeByProperty('', 2024);
    }

    @isTest
    static void selectEnrollmentByPropertyId_excludesWB10MigratedMembers(){
        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel WB10 Exclusion',
            Hotel_Id__c = 'HOTELWB1',
            PMSHotelId__c = 'HOTELWB1'
        );
        insert property;

        List<Account> accounts = TestDataFactory.createPersonAccounts(2, true);
        List<Id> contactIds = new List<Id>();
        for (Account acc : [SELECT PersonContactId FROM Account WHERE Id IN :accounts]) {
            contactIds.add(acc.PersonContactId);
        }

        Date today = Date.today();
        List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>{
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[0],
                MembershipNumber = 'WB10000001',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterDate__c = today,
                RegisterProperty__c = property.Id
            ),
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[1],
                MembershipNumber = 'WB260099',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterDate__c = today,
                RegisterProperty__c = property.Id
            )
        };
        insert members;

        Test.startTest();
        List<AggregateResult> results = ChartSelector.selectEnrollmentByPropertyId(property.Hotel_Id__c, today.year());
        Test.stopTest();

        Integer totalForCurrentMonth = 0;
        for (AggregateResult ar : results) {
            if ((Integer) ar.get('year') == today.year() && (Integer) ar.get('month') == today.month()) {
                totalForCurrentMonth = (Integer) ar.get('total');
            }
        }
        Assert.areEqual(1, totalForCurrentMonth,
            'WB10-prefixed legacy WeChat migration member should be excluded from the property enrollment chart');
    }

    @isTest
    static void selectEnrollmentByPropertyId_orgWide_excludesWB10MigratedMembers(){
        new ChartSelector();

        LoyaltyProgram program = new LoyaltyProgram(Name = 'withBanyan');
        insert program;

        Property__c property = new Property__c(
            Name = 'Test Hotel WB10 Exclusion OrgWide',
            Hotel_Id__c = 'HOTELWB3',
            PMSHotelId__c = 'HOTELWB3'
        );
        insert property;

        List<Account> accounts = TestDataFactory.createPersonAccounts(2, true);
        List<Id> contactIds = new List<Id>();
        for (Account acc : [SELECT PersonContactId FROM Account WHERE Id IN :accounts]) {
            contactIds.add(acc.PersonContactId);
        }

        Date today = Date.today();
        List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>{
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[0],
                MembershipNumber = 'WB10000003',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterDate__c = today,
                RegisterProperty__c = property.Id
            ),
            new LoyaltyProgramMember(
                ProgramId = program.Id,
                ContactId = contactIds[1],
                MembershipNumber = 'WB260097',
                MemberStatus = 'Active',
                EnrollmentDate = today,
                RegisterDate__c = today,
                RegisterProperty__c = property.Id
            )
        };
        insert members;

        Test.startTest();
        List<AggregateResult> results = ChartSelector.selectEnrollmentByPropertyId(null, today.year());
        Test.stopTest();

        Integer totalForCurrentMonth = 0;
        for (AggregateResult ar : results) {
            if ((Integer) ar.get('year') == today.year() && (Integer) ar.get('month') == today.month()) {
                totalForCurrentMonth = (Integer) ar.get('total');
            }
        }
        Assert.areEqual(1, totalForCurrentMonth,
            'WB10-prefixed legacy WeChat migration member should be excluded from the org-wide enrollment chart');
    }
}
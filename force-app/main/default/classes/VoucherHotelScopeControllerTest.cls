@isTest
private class VoucherHotelScopeControllerTest {
    private static List<Property__c> createProperties() {
        List<Property__c> props = new List<Property__c>();
        for (Integer i = 1; i <= 3; i++) {
            props.add(new Property__c(
                Name = 'Test Property ' + i,
                Hotel_Id__c = 'TEST_HOTEL_' + i,
                PMSInstance__c = 'INST1',
                PMSHotelId__c = 'PHID' + i
            ));
        }
        insert props;
        return props;
    }

    private static VoucherDefinition createVoucherDefinition(String scope) {
        VoucherDefinition vd = new VoucherDefinition(
            Name = 'Def',
            Participating_Hotel_Scope__c = scope,
            Category__c = 'Instant Perk',
            EffectiveDate = Date.today(),
            ExpirationDate = Date.today().addDays(30),
            ImageUrl = 'http://example.com/img',
            Terms_and_Conditions__c = 'Terms ',
            UsageCondition__c = 'Usage ',
            Description = 'Desc ',
            ExpirationType = 'FixedDate',
            Type = 'FixedValue',
            FaceValue = 1
        );
        insert vd;
        return vd;
    }

    // ==================== getInitData ====================

    @isTest
    static void getInitData_HQScope_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('HQ');

        Test.startTest();
        VoucherHotelScopeController.InitWrapper w =
            VoucherHotelScopeController.getInitData(vd.Id);
        Test.stopTest();

        System.assertNotEquals(null, w);
        System.assertEquals('HQ', w.currentScope);
        System.assertNotEquals(null, w.scopeOptions);
        System.assertEquals(0, w.selectedPropertyIds.size());
        System.assertEquals(props.size(), w.properties.size());
    }

    @isTest
    static void getInitData_WithSelectedHotels_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('Selected hotels');

        insert new List<Voucher_Participate_Hotel__c>{
            new Voucher_Participate_Hotel__c(
                Property__c = props[0].Id,
                Voucher_Definition__c = vd.Id,
                Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[0].Id, vd.Id)
            ),
            new Voucher_Participate_Hotel__c(
                Property__c = props[1].Id,
                Voucher_Definition__c = vd.Id,
                Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[1].Id, vd.Id)
            )
        };

        Test.startTest();
        VoucherHotelScopeController.InitWrapper w =
            VoucherHotelScopeController.getInitData(vd.Id);
        Test.stopTest();

        System.assertEquals('Selected hotels', w.currentScope);
        System.assertEquals(2, w.selectedPropertyIds.size());
        System.assert(w.selectedPropertyIds.contains(props[0].Id));
        System.assert(w.selectedPropertyIds.contains(props[1].Id));
    }

    // ==================== saveVoucherHotelScope ====================

    @isTest
    static void saveVoucherHotelScope_NonSelectedScope_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('Selected hotels');

        insert new Voucher_Participate_Hotel__c(
            Property__c = props[0].Id,
            Voucher_Definition__c = vd.Id,
            Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[0].Id, vd.Id)
        );

        Test.startTest();
        VoucherHotelScopeController.saveVoucherHotelScope(vd.Id, 'HQ', null);
        Test.stopTest();

        VoucherDefinition updated = [
            SELECT Participating_Hotel_Scope__c FROM VoucherDefinition WHERE Id = :vd.Id
        ];
        System.assertEquals('HQ', updated.Participating_Hotel_Scope__c);

        List<Voucher_Participate_Hotel__c> remaining = [
            SELECT Id FROM Voucher_Participate_Hotel__c WHERE Voucher_Definition__c = :vd.Id
        ];
        System.assertEquals(0, remaining.size(), 'Existing records should be deleted when scope is not Selected hotels');
    }

    @isTest
    static void saveVoucherHotelScope_SelectedHotels_NullIds_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('HQ');

        Test.startTest();
        VoucherHotelScopeController.saveVoucherHotelScope(vd.Id, 'Selected hotels', null);
        Test.stopTest();

        VoucherDefinition updated = [
            SELECT Participating_Hotel_Scope__c FROM VoucherDefinition WHERE Id = :vd.Id
        ];
        System.assertEquals('Selected hotels', updated.Participating_Hotel_Scope__c);

        List<Voucher_Participate_Hotel__c> remaining = [
            SELECT Id FROM Voucher_Participate_Hotel__c WHERE Voucher_Definition__c = :vd.Id
        ];
        System.assertEquals(0, remaining.size());
    }

    @isTest
    static void saveVoucherHotelScope_SelectedHotels_EmptyList_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('Selected hotels');

        insert new Voucher_Participate_Hotel__c(
            Property__c = props[0].Id,
            Voucher_Definition__c = vd.Id,
            Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[0].Id, vd.Id)
        );

        Test.startTest();
        VoucherHotelScopeController.saveVoucherHotelScope(
            vd.Id,
            'Selected hotels',
            new List<Id>()
        );
        Test.stopTest();

        List<Voucher_Participate_Hotel__c> remaining = [
            SELECT Id FROM Voucher_Participate_Hotel__c WHERE Voucher_Definition__c = :vd.Id
        ];
        System.assertEquals(0, remaining.size());
    }

    @isTest
    static void saveVoucherHotelScope_SelectedHotels_InsertNew_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('HQ');

        Test.startTest();
        VoucherHotelScopeController.saveVoucherHotelScope(
            vd.Id,
            'Selected hotels',
            new List<Id>{props[0].Id, props[1].Id}
        );
        Test.stopTest();

        Set<Id> resultIds = new Set<Id>();
        for (Voucher_Participate_Hotel__c vph : [
            SELECT Property__c FROM Voucher_Participate_Hotel__c
            WHERE Voucher_Definition__c = :vd.Id
        ]) {
            resultIds.add(vph.Property__c);
        }
        System.assertEquals(2, resultIds.size());
        System.assert(resultIds.contains(props[0].Id));
        System.assert(resultIds.contains(props[1].Id));
    }

    @isTest
    static void saveVoucherHotelScope_SelectedHotels_UpdateExisting_test() {
        List<Property__c> props = createProperties();
        VoucherDefinition vd = createVoucherDefinition('Selected hotels');

        insert new List<Voucher_Participate_Hotel__c>{
            new Voucher_Participate_Hotel__c(
                Property__c = props[0].Id,
                Voucher_Definition__c = vd.Id,
                Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[0].Id, vd.Id)
            ),
            new Voucher_Participate_Hotel__c(
                Property__c = props[1].Id,
                Voucher_Definition__c = vd.Id,
                Unique_Key__c = VoucherHotelKeyUtil.buildKey(props[1].Id, vd.Id)
            )
        };

        Test.startTest();
        VoucherHotelScopeController.saveVoucherHotelScope(
            vd.Id,
            'Selected hotels',
            new List<Id>{props[1].Id, props[2].Id}
        );
        Test.stopTest();

        Set<Id> resultIds = new Set<Id>();
        for (Voucher_Participate_Hotel__c vph : [
            SELECT Property__c FROM Voucher_Participate_Hotel__c
            WHERE Voucher_Definition__c = :vd.Id
        ]) {
            resultIds.add(vph.Property__c);
        }
        System.assertEquals(2, resultIds.size());
        System.assert(resultIds.contains(props[1].Id));
        System.assert(resultIds.contains(props[2].Id));
        System.assert(!resultIds.contains(props[0].Id), 'Removed property should be deleted');
    }

    @isTest
    static void picklistOption_Constructor_test() {
        VoucherHotelScopeController.PicklistOption opt =
            new VoucherHotelScopeController.PicklistOption('HQ Label', 'HQ');
        System.assertEquals('HQ Label', opt.label);
        System.assertEquals('HQ', opt.value);
    }
}
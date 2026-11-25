public with sharing class VoucherHotelScopeController {

    public class InitWrapper {
        @AuraEnabled public String currentScope;
        @AuraEnabled public List<PicklistOption> scopeOptions;
        @AuraEnabled public List<Id> selectedPropertyIds;
        @AuraEnabled public List<Property__c> properties;
    }

    public class PicklistOption {
        @AuraEnabled public String label;
        @AuraEnabled public String value;
        public PicklistOption(String label, String value) {
            this.label = label; this.value = value;
        }
    }

    @AuraEnabled(cacheable=false)
    public static InitWrapper getInitData(Id voucherDefinitionId) {
        InitWrapper w = new InitWrapper();

        VoucherDefinition  vd = [
            SELECT Id, Participating_Hotel_Scope__c
            FROM VoucherDefinition 
            WHERE Id = :voucherDefinitionId
            LIMIT 1
        ];
        w.currentScope = vd.Participating_Hotel_Scope__c;

        w.scopeOptions = new List<PicklistOption>();
        for (Schema.PicklistEntry pe : VoucherDefinition.Participating_Hotel_Scope__c
                .getDescribe().getPicklistValues()) {
            if (pe.isActive()) {
                w.scopeOptions.add(new PicklistOption(pe.getLabel(), pe.getValue()));
            }
        }

        w.selectedPropertyIds = new List<Id>();
        Set<Id> selectedIdSet = new Set<Id>();
        for (Voucher_Participate_Hotel__c vph : [
            SELECT Property__c FROM Voucher_Participate_Hotel__c
            WHERE Voucher_Definition__c = :voucherDefinitionId
        ]) {
            selectedIdSet.add(vph.Property__c);
        }
        w.selectedPropertyIds = new List<Id>(selectedIdSet);

        w.properties = [
            SELECT Id, Name, Hotel_Id__c, Country_Code__c, Brand__c,Onboarding_Date__c,Offboarding_Date__c
            FROM Property__c
            ORDER BY Name
        ];
        return w;
    }

    @AuraEnabled
    public static void saveVoucherHotelScope(
        Id voucherDefinitionId, String scope, List<Id> propertyIds
    ) {
        update new VoucherDefinition(
            Id = voucherDefinitionId,
            Participating_Hotel_Scope__c = scope
        );

        List<Voucher_Participate_Hotel__c> existing = [
            SELECT Id, Property__c FROM Voucher_Participate_Hotel__c
            WHERE Voucher_Definition__c = :voucherDefinitionId
        ];

        if (scope != 'Selected hotels') {
            if (!existing.isEmpty()) delete existing;
            return;
        }

        Set<Id> newPropertyIds = new Set<Id>(
            propertyIds == null ? new List<Id>() : propertyIds
        );

        List<Voucher_Participate_Hotel__c> toDelete = new List<Voucher_Participate_Hotel__c>();
        for (Voucher_Participate_Hotel__c vph : existing) {
            if (!newPropertyIds.contains(vph.Property__c)) toDelete.add(vph);
        }
        if (!toDelete.isEmpty()) delete toDelete;

        List<Voucher_Participate_Hotel__c> toUpsert = new List<Voucher_Participate_Hotel__c>();
        for (Id propId : newPropertyIds) {
            toUpsert.add(new Voucher_Participate_Hotel__c(
                Property__c = propId,
                Voucher_Definition__c = voucherDefinitionId,
                Unique_Key__c = VoucherHotelKeyUtil.buildKey(propId, voucherDefinitionId)
            ));
        }
        if (!toUpsert.isEmpty()) {
            Database.upsert(toUpsert, Voucher_Participate_Hotel__c.Unique_Key__c, true);
        }
    }
}
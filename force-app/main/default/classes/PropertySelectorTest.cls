@isTest
public class PropertySelectorTest {
    public virtual class PropertySelectorMock implements PropertySelector.IPropertySelector{
        public virtual Property__c selectPropertyByHotelId(String hotelId){
            return new Property__c();
        }
        public virtual Property__c selectPropertyByPMSHotelId(String pmsHotelId){
            return new Property__c();
        }
        public virtual List<Property__c> selectPropertyByHotelIds(Set<String> hotelIds){
            return new List<Property__c>();
        }
        public virtual List<Property__c> selectPropertyByHotelSFIds(Set<Id> hotelIds){
            return new List<Property__c>();
        }
        public virtual Map<Id, Property__c> selectMapPropertyByHotelSFIds(Set<Id> hotelIds){
            return new Map<Id, Property__c>();
        }
        public virtual List<Property__c> selectPropertyByInstanceId(String instanceId){
            return new List<Property__c>();
        }
        public virtual List<PropertyFacility__c> selectAvailableFacilityByHotelId(Set<String> hotelId){
            return new List<PropertyFacility__c>();
        }
        public virtual List<PropertyFacility__c> selectAvailableFacilityByPropertyId(Set<Id> propertyId){
            return new List<PropertyFacility__c>();
        }
        public virtual List<PropertyTax__c>    selectPropertyTax(String hotelId){
            return new List<PropertyTax__c>();
        }
    }
    @isTest
    static void selectPropertyByHotelId(){
        PropertySelector.selectPropertyByHotelId('');

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyByHotelId('');
    }
    @isTest
    static void selectPropertyByPMSHotelId(){
        PropertySelector.selectPropertyByPMSHotelId('');

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyByPMSHotelId('');
    }
    @isTest
    static void selectPropertyByHotelIds(){
        PropertySelector.selectPropertyByHotelIds(new Set<String>());

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyByHotelIds(new Set<String>());
    }
    @isTest
    static void selectPropertyByHotelSFIds(){
        PropertySelector.selectPropertyByHotelSFIds(new Set<Id>());

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyByHotelSFIds(new Set<Id>());
    }
    @isTest
    static void selectMapPropertyByHotelSFIds(){
        PropertySelector.selectMapPropertyByHotelSFIds(new Set<Id>());

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectMapPropertyByHotelSFIds(new Set<Id>());
    }
    @isTest
    static void selectPropertyByInstanceId(){
        PropertySelector.selectPropertyByInstanceId('');

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyByInstanceId('');
    }
    @isTest
    static void selectAvailableFacilityByHotelId(){
        PropertySelector.selectAvailableFacilityByHotelId(new Set<String>());

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectAvailableFacilityByHotelId(new Set<String>());
    }
    @isTest
    static void selectAvailableFacilityByPropertyId(){
        PropertySelector.selectAvailableFacilityByPropertyId(new Set<Id>());

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectAvailableFacilityByPropertyId(new Set<Id>());
    }
    @isTest 
    static void  selectPropertyTax(){
        PropertySelector.selectPropertyTax('');

        PropertySelector.setInstance(new PropertySelectorMock());
        PropertySelector.selectPropertyTax('');
    }
}
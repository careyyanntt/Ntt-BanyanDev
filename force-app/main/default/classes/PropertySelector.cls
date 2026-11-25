public without sharing class PropertySelector {
    public interface IPropertySelector {
        Property__c         selectPropertyByHotelId(String hotelId);
        Property__c         selectPropertyByPMSHotelId(String pmsHotelId);
        List<Property__c>   selectPropertyByHotelIds(Set<String> hotelIds);
        List<Property__c>   selectPropertyByHotelSFIds(Set<Id> hotelIds);
        Map<Id,Property__c>   selectMapPropertyByHotelSFIds(Set<Id> hotelIds);
        List<Property__c>   selectPropertyByInstanceId(String instanceId);
        List<PropertyFacility__c>   selectAvailableFacilityByHotelId(Set<String> hotelId);
        List<PropertyFacility__c>   selectAvailableFacilityByPropertyId(Set<Id> propertyId);
        List<PropertyTax__c>    selectPropertyTax(String hotelId);
    }
    @TestVisible 
    private static IPropertySelector instance; 
    public static IPropertySelector getInstance(){
        if(PropertySelector.instance == null)  setInstance(new PropertySelectorImpl());
        return PropertySelector.instance;
    }
    public static void setInstance(IPropertySelector thisInstance){
        PropertySelector.instance = thisInstance;
    }
    public PropertySelector() {}
    
    public static Property__c         selectPropertyByHotelId(String hotelId){
        return getInstance().selectPropertyByHotelId(hotelId);
    }
    public static Property__c         selectPropertyByPMSHotelId(String pmsHotelId){
        return getInstance().selectPropertyByPMSHotelId(pmsHotelId);
    }

    public static List<Property__c>   selectPropertyByHotelIds(Set<String> hotelIds){
        return getInstance().selectPropertyByHotelIds(hotelIds);
    }
    public static List<Property__c>   selectPropertyByHotelSFIds(Set<Id> hotelIds){
        return getInstance().selectPropertyByHotelSFIds(hotelIds);
    }
    public static Map<Id,Property__c>   selectMapPropertyByHotelSFIds(Set<Id> hotelIds){
        return getInstance().selectMapPropertyByHotelSFIds(hotelIds);
    }
    public static List<Property__c>   selectPropertyByInstanceId(String instanceId){
        return getInstance().selectPropertyByInstanceId(instanceId);
    }

    public static List<PropertyFacility__c>   selectAvailableFacilityByHotelId(Set<String> hotelId){
        return getInstance().selectAvailableFacilityByHotelId(hotelId);
    }
    public static List<PropertyFacility__c>   selectAvailableFacilityByPropertyId(Set<Id> propertyId){
        return getInstance().selectAvailableFacilityByPropertyId(propertyId);
    }
    public static List<PropertyTax__c>    selectPropertyTax(String hotelId){
        return getInstance().selectPropertyTax(hotelId);
    }

    public class PropertySelectorImpl implements IPropertySelector{
        public Property__c         selectPropertyByHotelId(String hotelId){
            List<Property__c> property = selectPropertyByHotelIds(new Set<String>{hotelId});
            if(!property.isEmpty()) return property.get(0);
            return new Property__c();
        }
        public Property__c         selectPropertyByPMSHotelId(String pmsHotelId){
            List<Property__c> properties = [SELECT Id, Name, Hotel_Id__c,PMSHotelId__c, PMSInstance__c,PostStaySurveyId__c  FROM Property__c  WHERE PMSHotelId__c = :pmsHotelId ];
            if(!properties.isEmpty()) return properties.get(0);
            return new Property__c();        
        }
        public List<Property__c>   selectPropertyByHotelIds(Set<String> hotelIds){
            return [SELECT Id, Name, Hotel_Id__c,PMSInstance__c,PostStaySurveyId__c ,PMSHotelId__c, Onboarding_Date__c, Offboarding_Date__c
                    FROM Property__c 
                    WHERE Hotel_Id__c in :hotelIds ];
        }
        public List<Property__c>   selectPropertyByHotelSFIds(Set<Id> hotelIds){
            return [SELECT Id, Name, Hotel_Id__c,PMSInstance__c,PostStaySurveyId__c 
                    FROM Property__c 
                    WHERE Id in :hotelIds ];
        }
        public Map<Id,Property__c>   selectMapPropertyByHotelSFIds(Set<Id> hotelIds){
            Map<Id, Property__c> propertiesById = new Map<Id, Property__c>();
            List<Property__c> properties = selectPropertyByHotelSFIds(hotelIds);

            for(Property__c eachProperty : properties){
                propertiesById.put(eachProperty.Id, eachProperty );
            }
            return propertiesById;
            
        }
        public List<Property__c>   selectPropertyByInstanceId(String instanceId){
            return [SELECT Id, Name, Hotel_Id__c,PMSInstance__c,PostStaySurveyId__c 
                    FROM Property__c 
                    WHERE PMSInstance__c=:instanceId and PMSInstance__c != null ];
        }
        public List<PropertyFacility__c>   selectAvailableFacilityByHotelId(Set<String> hotelId){
            return [SELECT Id, 
                            Name, 
                            EffectiveDate__c, 
                            Property__c,
                            Property__r.Hotel_Id__c, 
                            ExpirationDate__c, 
                            Status__c, 
                            FacilityName__c 
                    FROM PropertyFacility__c 
                    WHERE Property__r.Hotel_Id__c in:hotelId and 
                            EffectiveDate__c <= TODAY and 
                            (ExpirationDate__c >= TODAY or ExpirationDate__c = null) and 
                            Status__c = 'Active'
            ];
        }
        public List<PropertyFacility__c>   selectAvailableFacilityByPropertyId(Set<Id> propertyId){
            return [SELECT Id, 
                            Name, 
                            EffectiveDate__c, 
                            Property__c, 
                            Property__r.Hotel_Id__c,
                            ExpirationDate__c, 
                            Status__c, 
                            FacilityName__c 
                    FROM PropertyFacility__c 
                    WHERE Property__c in:propertyId and 
                            EffectiveDate__c <= TODAY and 
                            (ExpirationDate__c >= TODAY or ExpirationDate__c = null) and 
                            Status__c = 'Active'
            ];
        }
        public List<PropertyTax__c> selectPropertyTax(String hotelId){
            return [SELECT Id, 
                            Property__c, 
                            Property__r.Hotel_Id__c, 
                            TaxType__c, 
                            TaxRate__c, 
                            TaxDescription__c
                    FROM PropertyTax__c 
                    WHERE Property__r.Hotel_Id__c =:hotelId

            ];
        }
    }
}
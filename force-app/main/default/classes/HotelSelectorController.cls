public without sharing class HotelSelectorController {
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getInitData() {
        Map<String, Object> result = new Map<String, Object>();
        User currentUser = [SELECT Id, Profile.Name, Hotel_Id__c FROM User WHERE Id = :UserInfo.getUserId()];

        Boolean canSelect = false;
        String hqProfileName = '';
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            hqProfileName = params[0].HQ_Profile_Name__c;
        }

        if (String.isNotBlank(hqProfileName)) {
            List<String> hqProfiles = hqProfileName.split(';');
            for (String p : hqProfiles) {
                if (p.trim().equalsIgnoreCase(currentUser.Profile.Name.trim())) {
                    canSelect = true;
                    break;
                }
            }
        }
        
        List<Map<String, String>> options = new List<Map<String, String>>();
        if (canSelect) {
            List<Property__c> hotels = [SELECT Id, Hotel_Id__c  FROM Property__c Order by Hotel_Id__c ];
            for (Property__c h : hotels) {
                options.add(new Map<String, String>{'label' => h.Hotel_Id__c, 'value' => h.Hotel_Id__c});
            }
        } else {
            options.add(new Map<String, String>{'label' => currentUser.Hotel_Id__c, 'value' => currentUser.Hotel_Id__c});
        }
        
        result.put('canSelect', canSelect);
        result.put('options', options);
        result.put('defaultHotelId', currentUser.Hotel_Id__c);
        return result;
    }
}
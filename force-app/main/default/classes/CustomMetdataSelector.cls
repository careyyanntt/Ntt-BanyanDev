public without sharing class CustomMetdataSelector {
    public interface ICustomMetdataSelector {
        List<APICredential__mdt>        selectAPIcredentialByNames(Set<String> apiNames);
        Map<String, APICredential__mdt> selectMapAPIcredentialByNames(Set<String> apiNames);
    }
    @TestVisible 
    private static ICustomMetdataSelector instance; 
    public static ICustomMetdataSelector getInstance(){
        if(CustomMetdataSelector.instance == null)  setInstance(new CustomMetdataSelectorImpl());
        return CustomMetdataSelector.instance;
    }
    public static void setInstance(ICustomMetdataSelector thisInstance){
        CustomMetdataSelector.instance = thisInstance;
    }
    public CustomMetdataSelector() {}
    
    public static List<APICredential__mdt> selectAPIcredentialByNames(Set<String> apiNames){
        return getInstance().selectAPIcredentialByNames(apiNames);
    }
    public static Map<String, APICredential__mdt> selectMapAPIcredentialByNames(Set<String> apiNames){
        return getInstance().selectMapAPIcredentialByNames(apiNames);
    }
    

    public class CustomMetdataSelectorImpl implements ICustomMetdataSelector{
        public List<APICredential__mdt> selectAPIcredentialByNames(Set<String> apiNames){
            return [SELECT Id, 
                            DeveloperName, 
                            MasterLabel, 
                            Language, 
                            NamespacePrefix, 
                            Label, 
                            QualifiedApiName, 
                            SystemModstamp, 
                            DomainURL__c, 
                            APIKey__c, 
                            APISecret__c,
                            SigningKey__c
                    FROM APICredential__mdt
                    WHERE DeveloperName in:apiNames
            ];
        }
        public Map<String, APICredential__mdt> selectMapAPIcredentialByNames(Set<String> apiNames){
            Map<String, APICredential__mdt> apiByName = new Map<String, APICredential__mdt>();
            List<APICredential__mdt> apiCredentials = selectAPIcredentialByNames(apiNames);
            for(APICredential__mdt eachAPI: apiCredentials){
                apiByName.put(eachAPI.DeveloperName, eachAPI);
            }
            return apiByName;
        }
    }
}
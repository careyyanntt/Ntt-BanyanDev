@isTest
public class CustomMetdataSelectorTest {
    public class CustomMetdataSelectorMock implements CustomMetdataSelector.ICustomMetdataSelector{
        public List<APICredential__mdt> selectAPIcredentialByNames(Set<String> apiNames){
            return new List<APICredential__mdt>();
        }
        public Map<String, APICredential__mdt> selectMapAPIcredentialByNames(Set<String> apiNames){
            return new Map<String, APICredential__mdt>();
        }
    }
    @isTest
    static void selectAPIcredentialByNames(){
        CustomMetdataSelector.selectAPIcredentialByNames(new Set<String>());

        CustomMetdataSelector.setInstance(new CustomMetdataSelectorMock());
        CustomMetdataSelector.selectAPIcredentialByNames(new Set<String>());
    }
    @isTest
    static void selectMapAPIcredentialByNames(){
        CustomMetdataSelector.selectMapAPIcredentialByNames(new Set<String>());

        CustomMetdataSelector.setInstance(new CustomMetdataSelectorMock());
        CustomMetdataSelector.selectMapAPIcredentialByNames(new Set<String>());
    }
}
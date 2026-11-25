@isTest
public class CurrencySelectorTest {
    public class CurrencySelectorMock implements CurrencySelector.ICurrencySelector{
        public List<Currency__c> selectCurrencyByCode(Set<String> currencyCodes){
            return new List<Currency__c>();
        }
        public Map<String, Currency__c> selectLatestCurrencyByCode(Set<String> currencyCodes){
            return new Map<String, Currency__c>();
        }
    }
    @isTest
    static void selectCurrencyByCode(){
        CurrencySelector.selectCurrencyByCode(new Set<String>());

        CurrencySelector.setInstance(new CurrencySelectorMock());
        CurrencySelector.selectCurrencyByCode(new Set<String>());
    }
    @isTest
    static void selectLatestCurrencyByCode(){
        CurrencySelector.selectLatestCurrencyByCode(new Set<String>());

        CurrencySelector.setInstance(new CurrencySelectorMock());
        CurrencySelector.selectLatestCurrencyByCode(new Set<String>());
    }
}
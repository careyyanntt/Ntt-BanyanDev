public with sharing class CurrencySelector {
    public interface ICurrencySelector {
        List<Currency__c> selectCurrencyByCode(Set<String> currencyCodes);
        Map<String, Currency__c> selectLatestCurrencyByCode(Set<String> currencyCodes);
    }
    @TestVisible 
    private static ICurrencySelector instance; 
    public static ICurrencySelector getInstance(){
        if(CurrencySelector.instance == null)  setInstance(new CurrencySelectorImpl());
        return CurrencySelector.instance;
    }
    public static void setInstance(ICurrencySelector thisInstance){
        CurrencySelector.instance = thisInstance;
    }
    public CurrencySelector() {}
    
    public static List<Currency__c> selectCurrencyByCode(Set<String> currencyCodes){
        return getInstance().selectCurrencyByCode(currencyCodes);
    }
    public static Map<String, Currency__c> selectLatestCurrencyByCode(Set<String> currencyCodes){
        return getInstance().selectLatestCurrencyByCode(currencyCodes);
    }

    public class CurrencySelectorImpl implements ICurrencySelector{
        public List<Currency__c> selectCurrencyByCode(Set<String> currencyCodes){
            return [SELECT  Id, 
                            CurrencyCode__c, 
                            ExchangeDate__c, 
                            USD__c, 
                            SGD__c
            FROM Currency__c 
            WHERE CurrencyCode__c in:currencyCodes
            ORDER BY ExchangeDate__c DESC NULLS LAST
            ];
        }
        public Map<String, Currency__c> selectLatestCurrencyByCode(Set<String> currencyCodes){
            Map<String, Currency__c> currencyByCode = new Map<String, Currency__c>();
            List<Currency__c> currencies = selectCurrencyByCode(currencyCodes);
            for(Currency__c eachCurrency :currencies){
                if(!currencyByCode.containsKey(eachCurrency.CurrencyCode__c)){
                    currencyByCode.put(eachCurrency.CurrencyCode__c, eachCurrency);
                }
            }
            return currencyByCode;
        }
    }
}
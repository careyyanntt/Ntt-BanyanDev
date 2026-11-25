/**
 * Selector class centralising all SOQL for the Property enrollment/tier-change dashboard charts.
 *
 * This service can be called by:
 * - ChartController
 *
 * Key Features:
 * - Property enrollment-by-month and tier-change-by-month aggregate queries
 *
 * @group Loyalty
 *
 * History:
 * 2026-08-06: DigitalAlchemy
 * Excluded WB10-prefixed MembershipNumber records from selectEnrollmentByPropertyId — WB10 is the
 * legacy WeChat Mini Program data-migration batch (Weber-confirmed); those backfilled members were
 * inflating the Property Member Enrolment chart under whichever hotel they were migrated to, while
 * genuine new WeChat-channel enrollments (non-WB10) must remain visible per property.
 *
 */
public with sharing class ChartSelector {
    public interface IChartSelector {
        List<AggregateResult> selectEnrollmentByPropertyId(String hotelId, Integer scopeYear);
        List<AggregateResult> selectTierChangeByProperty(String hotelId, Integer scopeYear);
    }
    @TestVisible 
    private static IChartSelector instance; 
    public static IChartSelector getInstance(){
        if(ChartSelector.instance == null)  setInstance(new ChartSelectorImpl());
        return ChartSelector.instance;
    }
    public static void setInstance(IChartSelector thisInstance){
        ChartSelector.instance = thisInstance;
    }
    public ChartSelector() {}
    
    public static List<AggregateResult> selectEnrollmentByPropertyId(String hotelId, Integer scopeYear){
        return getInstance().selectEnrollmentByPropertyId(hotelId, scopeYear);
    }
    public static List<AggregateResult> selectTierChangeByProperty(String hotelId, Integer scopeYear){
        return getInstance().selectTierChangeByProperty(hotelId, scopeYear);
    }

    public class ChartSelectorImpl implements IChartSelector{
        public List<AggregateResult> selectEnrollmentByPropertyId(String hotelId, Integer scopeYear){
            Integer yearMinus1 = scopeYear -1;
            if(hotelId != null) return [
                SELECT  RegisterProperty__r.Hotel_Id__c     property,
                        CALENDAR_YEAR(RegisterDate__c)      year,
                        CALENDAR_MONTH(RegisterDate__c)     month,
                        Count(Id)                           total
                FROM LoyaltyProgramMember
                WHERE   RegisterProperty__r.Hotel_Id__c =: hotelId      AND
                        CALENDAR_YEAR(RegisterDate__c) >= :yearMinus1   AND
                        CALENDAR_YEAR(RegisterDate__c) <= :scopeYear    AND
                        (NOT MembershipNumber LIKE 'WB10%')
                GROUP BY    RegisterProperty__r.Hotel_Id__c,
                            CALENDAR_YEAR(RegisterDate__c),
                            CALENDAR_MONTH(RegisterDate__c)
            ];
            return [
                SELECT
                        CALENDAR_YEAR(RegisterDate__c)      year,
                        CALENDAR_MONTH(RegisterDate__c)     month,
                        Count(Id)                           total
                FROM LoyaltyProgramMember
                WHERE
                        CALENDAR_YEAR(RegisterDate__c) >= :yearMinus1   AND
                        CALENDAR_YEAR(RegisterDate__c) <= :scopeYear    AND
                        (NOT MembershipNumber LIKE 'WB10%')
                GROUP BY
                            CALENDAR_YEAR(RegisterDate__c),
                            CALENDAR_MONTH(RegisterDate__c)
            ];
        }
        public List<AggregateResult> selectTierChangeByProperty(String hotelId, Integer scopeYear){
            Integer yearMinus1 = scopeYear -1;
            return [
                SELECT  TierChangeProperty__r.Hotel_Id__c     property, 
                        CALENDAR_YEAR(TierChangeDate__c)      year, 
                        CALENDAR_MONTH(TierChangeDate__c)     month, 
                        Count(Id)                           total 
                FROM LoyaltyMemberTier 
                WHERE   TierChangeProperty__r.Hotel_Id__c =: hotelId    AND 
                        CALENDAR_YEAR(TierChangeDate__c) >= :yearMinus1   AND 
                        CALENDAR_YEAR(TierChangeDate__c) <= :scopeYear
                GROUP BY    TierChangeProperty__r.Hotel_Id__c, 
                            CALENDAR_YEAR(TierChangeDate__c), 
                            CALENDAR_MONTH(TierChangeDate__c)
            ];
        }
    }
}
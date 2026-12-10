/**
 * Centralises all SOQL queries for Reservation__c and ReservationMasterData__c.
 *
 * History:
 * 2026-07-16: DigitalAlchemy
 * Added history block. Instant-perk once-only guard (Weber): selectQualifyCheckInReservationByContactIds
 * now selects Instant_Perk_Vouchers_Issued__c and excludes reservations already flagged —
 * the activation-time voucher path (VoucherCreationByReservation) must not re-issue.
 *
 * 2026-08-13: DigitalAlchemy
 * Added selectExistingReservationMasterDataIds — supports EnrollmentUtils.
 * updateRelatedReservationRecordsWithNewAccountId's guard against dangling RoomType__c/
 * RateType__c/PaymentMethod__c lookups (all three reference ReservationMasterData__c with a
 * strict, always-revalidated lookup filter — a dangling reference on any one of them blocks the
 * entire reservation-reparenting update, not just that field).
 *
 * 2026-09-21: DigitalAlchemy
 * Pinned apiVersion at 66.0. DO NOT RAISE TO 67.0. From 67.0 the SOQL in this class runs in
 * user mode, and EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId calls it for
 * Employee Portal front desk users who have no object permission on Reservation__c or
 * ReservationMasterData__c. The 2026-08-17 bump to 67.0 broke front desk enrolment of every
 * guest who already had an Account (member created, reservations never reparented) for five
 * weeks in PROD. ReservationSelectorPortalAccessTest fails if this is raised again. See the
 * pinned-class register in CLAUDE.md and
 * docs/rca/employee-portal-enrolment-reservation-selector-api-67-user-mode-rca.md.
 */
public with sharing class ReservationSelector {
    public interface IReservationSelector {
        List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId);
        Reservation__c selectReservationByCombinedKey(String combinedKey);
        List<Reservation__c> selectReservationByAccountId(Id accountId);
        List<Reservation__c> selectReservationToday();
        List<Reservation__c> selectMemberReservationToday();
        List<Reservation__c> selectReservationTodayByHotelId(String hotelId);
        List<Reservation__c> selectMemberReservationTodayByHotelId(String hotelId);
        List<Reservation__c> selectReservationOppMTDByHotelId(String hotelId, Date startDate);
        List<Reservation__c> selectQualifyReservationByAccountId(Id accountId);
        List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId,String excludeKey);
        List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds,Date startFromDate);
        Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds);
        List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys);
        Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids);
        List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate);
        List<EmailOTA__c>   selectAllOTADomain();
    }
    @TestVisible 
    private static IReservationSelector instance; 
    public static IReservationSelector getInstance(){
        if(ReservationSelector.instance == null)  setInstance(new ReservationSelectorImpl());
        return ReservationSelector.instance;
    }
    public static void setInstance(IReservationSelector thisInstance){
        ReservationSelector.instance = thisInstance;
    }
    public ReservationSelector() {}
    
    public static List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId){
        return getInstance().selectAllRelatedReservationsByAccountId(accountId);
    }
    public static Reservation__c selectReservationByCombinedKey(String combinedKey){
        return getInstance().selectReservationByCombinedKey(combinedKey);
    }
    public static List<Reservation__c> selectReservationByAccountId(Id accountId){
        return getInstance().selectReservationByAccountId(accountId);
    }
    public static List<Reservation__c> selectReservationToday(){
        return getInstance().selectReservationToday();
    }
    public static List<Reservation__c> selectMemberReservationToday(){
        return getInstance().selectMemberReservationToday();
    }
    public static List<Reservation__c> selectReservationTodayByHotelId(String hotelId){
        return getInstance().selectReservationTodayByHotelId(hotelId);
    }
    public static List<Reservation__c> selectMemberReservationTodayByHotelId(String hotelId){
        return getInstance().selectMemberReservationTodayByHotelId(hotelId);
    }
    public static List<Reservation__c> selectQualifyReservationByAccountId(Id accountId){
        return getInstance().selectQualifyReservationByAccountId(accountId);
    }
    public static List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId,String excludeKey){
        return getInstance().selectQualifyReservationByAccountIdThisYear(accountId,excludeKey);
    }
    public static List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds,Date startFromDate){
        return getInstance().selectQualifyReservationByAccountIdAndDate(accountIds,startFromDate);
    }
    public static List<Reservation__c> selectReservationOppMTDByHotelId(String hotelId,Date sinceDate){
        return getInstance().selectReservationOppMTDByHotelId(hotelId,sinceDate);
    }
    public static Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds){
        return getInstance().selectQualifyCheckInReservationByContactIds(contactIds);
    }
    public static List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys){
        return getInstance().selectReservationMasterdataByKey(keys);
    }
    public static Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids){
        return getInstance().selectExistingReservationMasterDataIds(ids);
    }
    public static List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate){
        return getInstance().selectQualifyReservationOverlaspe(accountId, startDate, endDate);
    }
    public static List<EmailOTA__c>   selectAllOTADomain(){
        return getInstance().selectAllOTADomain();
    }

    public class ReservationSelectorImpl implements IReservationSelector{

        public List<Reservation__c> selectAllRelatedReservationsByAccountId(Id accountId){
            // Get the list of field name for the object.
            String objectName = 'Reservation__c';
            List<Reservation__c> reservationList = new List<Reservation__c>();
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            // Perform the actual query and put the results in the Map that is returned.
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ' FROM ' + objectName;
            query += ' WHERE Guest__c =: accountId';
            query += ' ORDER BY LastModifiedDate DESC';
            reservationList = Database.query(query);
            return reservationList;
        }

        public Reservation__c selectReservationByCombinedKey(String combinedKey){
            // Get the list of field name for the object.
            String objectName = 'Reservation__c';
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            // Perform the actual query and put the results in the Map that is returned.
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ' FROM ' + objectName;
            query += ' WHERE combinedKey__c =: combinedKey';
            query += ' ORDER BY LastModifiedDate DESC';
            List<Reservation__c> reservationList = Database.query(query);
            return reservationList.isEmpty() ? null : reservationList[0];
        }

        public List<Reservation__c> selectReservationByAccountId(Id accountId){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , TotalUSDVerified__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE Guest__c = :accountId and MyHotelReservation__c = true
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        }
        public List<Reservation__c> selectReservationToday(){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , TotalUSDVerified__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE MyHotelReservation__c = true and Arrival_Date__c = TODAY and Reservation_Status__c in ('Confirmed','Checked In','Modified','Modified Sent Email','')
                ORDER BY CreatedDate DESC
            ];
        }

        public List<Reservation__c> selectReservationTodayByHotelId(String hotelId){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , TotalUSDVerified__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE Property__r.Hotel_Id__c = :hotelId and Arrival_Date__c = TODAY and Reservation_Status__c in ('Confirmed','Checked In','Modified','Modified Sent Email')
                ORDER BY CreatedDate DESC
            ];
        }

        public List<Reservation__c> selectReservationOppMTDByHotelId(String hotelId, Date sinceDate){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , IsQualifiedStay__c
                        ,Guest__r.WithBanyanMembershipNumber__c
						,Guest__r.withBanyanMembership__pr.RegisterDate__c
                FROM Reservation__c
                WHERE Property__r.Hotel_Id__c = :hotelId and Arrival_Date__c >=:sinceDate 
				and Reservation_Status__c in ('Confirmed','Checked In','Modified','Modified Sent Email','Checked Out')
                ORDER BY CreatedDate DESC
            ];
        }

        public List<Reservation__c> selectMemberReservationToday(){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , TotalUSDVerified__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE MyHotelReservation__c = true and Guest__r.WithBanyanMembershipNumber__c != null and Arrival_Date__c = TODAY and Reservation_Status__c in ('Confirmed','Checked In','Modified','Modified Sent Email') and Guest__r.withBanyanMembershipStatus__pc = 'Active'
                ORDER BY CreatedDate DESC
            ];
        }

        public List<Reservation__c> selectMemberReservationTodayByHotelId(String hotelId){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , TotalUSDVerified__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE Property__r.Hotel_Id__c = :hotelId and Guest__r.WithBanyanMembershipNumber__c != null and Arrival_Date__c = TODAY and Reservation_Status__c in ('Confirmed','Checked In','Modified','Modified Sent Email') and Guest__r.withBanyanMembershipStatus__pc = 'Active'
                ORDER BY CreatedDate DESC
            ];
        }

        public List<Reservation__c> selectQualifyReservationByAccountId(Id accountId){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , TotalUSDVerified__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE Guest__c = :accountId and IsQualifiedStay__c = true
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        }
        public List<Reservation__c> selectQualifyReservationByAccountIdThisYear(Id accountId,String excludeKey){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , TotalUSDVerified__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE   Guest__c = :accountId and 
                        IsQualifiedStay__c = true and 
                        Arrival_Date__c >= THIS_YEAR and 
                        combinedKey__c != :excludeKey
                ORDER BY CreatedDate DESC
            ];
        }
        public List<Reservation__c> selectQualifyReservationByAccountIdAndDate(Set<Id> accountIds,Date startFromDate){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , TotalUSDVerified__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE   Guest__c in :accountIds and 
                        IsQualifiedStay__c = true and 
                        Arrival_Date__c >= :startFromDate
                ORDER BY CreatedDate DESC
            ];
        }
        public Map<Id, List<Reservation__c>> selectQualifyCheckInReservationByContactIds(Set<Id> contactIds){
            List<Reservation__c> reservations = [SELECT  Id 
                                                        , Name
                                                        , Guest__c
                                                        , Guest__r.Name
                                                        , Guest__r.PersonContactId
                                                        , Adult_Count__c
                                                        , Advanced_Check_In__c
                                                        , Child_Count__c
                                                        , Email__c
                                                        , Email_Status__c
                                                        , Expected_Arrival__c
                                                        , Expected_Departure__c
                                                        , Hotel_Name__c
                                                        , Property__c
                                                        , Property__r.Name
                                                        , Property__r.Hotel_Id__c
                                                        , Reservation_Status__c
                                                        , Room_Class__c
                                                        , Room_Type__c
                                                        , VIP_Code__c
                                                        , Reservation_Id_PMS__c
                                                        , combinedKey__c
                                                        , Guest_First_Name__c
                                                        , Guest_Last_Name__c
                                                        , Arrival_Date__c
                                                        , Departure_Date__c 
                                                        , Total__c 
                                                        , TotalUSD__c
                                                        , TotalUSDVerified__c
                                                        , IsQualifiedStay__c
                                                        , NoOfNights__c
                                                        , NoOfNightsVerified__c
                                                        , Instant_Perk_Vouchers_Issued__c
                                                FROM Reservation__c
                                                WHERE   Guest__r.PersonContactId in :contactIds and
                                                        IsQualifiedStay__c = true and
                                                        Reservation_Status__c in ('Checked In','CheckedIn') and
                                                        Instant_Perk_Vouchers_Issued__c = false
                                            ];
            Map<Id, List<Reservation__c>> reservationByContactId = new Map<Id,List<Reservation__c>>();
            for(Reservation__c resv :reservations){
                if(reservationByContactId.containsKey(resv.Guest__r.PersonContactId)){
                    reservationByContactId.get(resv.Guest__r.PersonContactId).add(resv);
                }else{
                    reservationByContactId.put(resv.Guest__r.PersonContactId, new List<Reservation__c>{resv} );
                }
            }
            return reservationByContactId;
        }
        public List<ReservationMasterData__c> selectReservationMasterdataByKey(Set<String> keys){
            return [SELECT  Id,
                            ExternalKey__c,
                            Description__c,
                            IsQualify__c
                    FROM ReservationMasterData__c
                    WHERE ExternalKey__c in:keys
            ];
        }

        // Returns only the subset of the given Ids that currently exist as ReservationMasterData__c
        // records — the caller diffs this against the full set to find dangling lookup references
        // (RoomType__c/RateType__c/PaymentMethod__c on Reservation__c all point here).
        public Set<Id> selectExistingReservationMasterDataIds(Set<Id> ids){
            if(ids == null || ids.isEmpty()) return new Set<Id>();
            return new Map<Id, ReservationMasterData__c>(
                [SELECT Id FROM ReservationMasterData__c WHERE Id IN :ids]
            ).keySet();
        }
        public List<Reservation__c> selectQualifyReservationOverlaspe(Id accountId, Date startDate, Date endDate){
            return [
                SELECT  Id 
                        , Name
                        , Guest__c
                        , Guest__r.Name
                        , Adult_Count__c
                        , Advanced_Check_In__c
                        , Child_Count__c
                        , Email__c
                        , Email_Status__c
                        , Expected_Arrival__c
                        , Expected_Departure__c
                        , Hotel_Name__c
                        , Property__c
                        , Property__r.Name
                        , Reservation_Status__c
                        , Room_Class__c
                        , Room_Type__c
                        , VIP_Code__c
                        , Reservation_Id_PMS__c
                        , combinedKey__c
                        , Guest_First_Name__c
                        , Guest_Last_Name__c
                        , Arrival_Date__c
                        , Departure_Date__c 
                        , Total__c 
                        , TotalUSD__c
                        , TotalUSDVerified__c
                        , IsQualifiedStay__c
                        , NoOfNights__c
                        , NoOfNightsVerified__c
                FROM Reservation__c
                WHERE   ( Guest__c = :accountId and IsQualifiedStay__c = true and Reservation_Status__c = 'Checked Out' ) and  
                        (   
                            ( Arrival_Date__c >= :startDate and Arrival_Date__c <= :endDate ) or 
                            ( Departure_Date__c >= :startDate and Departure_Date__c <= :endDate )
                        )
                ORDER BY CreatedDate DESC
            ];
        }
        public List<EmailOTA__c> selectAllOTADomain(){
            return [SELECT Email__c FROM EmailOTA__c ];
        }
    }
}
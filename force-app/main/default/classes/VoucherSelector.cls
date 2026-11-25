/**
 * Centralises all SOQL for the Voucher object.
 *
 * History:
 * 2026-07-22: DigitalAlchemy
 * selectVoucherByReservationIds() now strips null/blank Ids before querying — defence-in-depth
 * guard: 'WHERE Reservation__c IN (null)' would otherwise match every Voucher with a blank
 * Reservation__c lookup org-wide.
 *
 * 2026-08-20: DigitalAlchemy
 * Added selectVoucherDefinitionByCodePrefix and replaced selectByMemberIdsAndDefinitionNames
 * with selectByMemberIdsAndDefinitionCodePrefixes: the VISA VoucherDefinition.Name values
 * drifted between orgs after an out-of-band Setup UI rename on 2026-08-03, silently zeroing
 * out the CSV upload cap counters and the comp-night voucher audit stamp in bg-prod/bg-full.
 * CodePrefix is stamped into every generated Voucher.VoucherCode and has stayed identical
 * across every org, so it replaces Name as the VISA definition lookup key.
 *
 * 2026-09-07: DigitalAlchemy
 * PINNED TO API 66.0 DELIBERATELY. DO NOT RAISE THIS CLASS TO 67.0.
 * From API 67.0 (Summer '26) Apex database operations default to user mode instead of
 * system mode, and it is the API version of the class holding the query that decides,
 * not the caller's. Every SOQL behind the Employee Portal voucher redemption screen lives
 * in this class, and those front desk staff are Experience Cloud users with no object
 * permission on Voucher, VoucherDefinition or VoucherVerification__c. Raising this class
 * to 67.0 on 2026-08-20 made selectVoucherById throw "sObject type 'Voucher' is not
 * supported" the instant the Redeem modal opened, so no PIN was issued and no verification
 * record was written. Voucher redemption was down at every hotel for 18 days.
 * Reverting to 66.0 restores system mode for these queries. Granting the portal profile
 * real object access is the proper fix and is tracked separately; until that ships,
 * raising this class to 67.0 takes redemption down again org-wide.
 *
 */
public without sharing class VoucherSelector {
    public interface IVoucherSelector {
        List<Voucher>               selectVoucherByAccountId(Id accountId);
        List<Voucher>               searchVoucherByVoucherNumber(String voucherNumber);
        List<Voucher>               selectVoucherByReservationIds(Set<Id> reservationIds);
        List<Voucher>               selectVoucherByMemberIds(Set<Id> memberIds);
        List<VoucherVerification__c> selectActiveVoucherVerification(Id voucherId);
        List<VoucherDefinition>     selectVoucherDefinitionByIds(Set<Id> voucherDefinitionIds);
        Voucher                     selectVoucherById(Id voucherId);
        VoucherDefinition           selectVoucherDefinitionByName(String name);
        VoucherDefinition           selectVoucherDefinitionByCodePrefix(String codePrefix);
        Integer                     countIssuedByDefinitionId(Id definitionId);
        Database.QueryLocator       selectVouchersForExpiration();
        List<Voucher>               selectByMemberIdsAndDefinitionCodePrefixes(Set<Id> memberIds, Set<String> codePrefixes);
    }
    @TestVisible 
    private static IVoucherSelector instance; 
    public static IVoucherSelector getInstance(){
        if(VoucherSelector.instance == null)  setInstance(new VoucherSelectorImpl());
        return VoucherSelector.instance;
    }
    public static void setInstance(IVoucherSelector thisInstance){
        VoucherSelector.instance = thisInstance;
    }
    public VoucherSelector() {}
    
    public static List<Voucher> selectVoucherByAccountId(Id accountId){
        return getInstance().selectVoucherByAccountId(accountId);
    }
    public static List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
        return getInstance().searchVoucherByVoucherNumber(voucherNumber);
    }
    public static List<Voucher> selectVoucherByReservationIds(Set<Id> reservationIds){
        return getInstance().selectVoucherByReservationIds(reservationIds);
    }
    public static List<Voucher> selectVoucherByMemberIds(Set<Id> memberIds){
        return getInstance().selectVoucherByMemberIds(memberIds);
    }
    public static List<VoucherVerification__c> selectActiveVoucherVerification(Id voucherId){
        return getInstance().selectActiveVoucherVerification(voucherId);
    }
    public static List<VoucherDefinition> selectVoucherDefinitionByIds(Set<Id> voucherDefinitionIds){
        return getInstance().selectVoucherDefinitionByIds(voucherDefinitionIds);
    }
    public static Voucher selectVoucherById(Id voucherId){
        return getInstance().selectVoucherById(voucherId);
    }
    public static VoucherDefinition selectVoucherDefinitionByName(String name){
        return getInstance().selectVoucherDefinitionByName(name);
    }
    public static VoucherDefinition selectVoucherDefinitionByCodePrefix(String codePrefix){
        return getInstance().selectVoucherDefinitionByCodePrefix(codePrefix);
    }
    public static Integer countIssuedByDefinitionId(Id definitionId){
        return getInstance().countIssuedByDefinitionId(definitionId);
    }
    public static Database.QueryLocator selectVouchersForExpiration(){
        return getInstance().selectVouchersForExpiration();
    }
    // Non-cancelled vouchers for the given members and definition code prefixes, newest
    // first. Used by VisaCardholderBatch.finish() to stamp the comp-night voucher audit
    // (added 2026-07-10 per BG demo feedback; switched from Name to CodePrefix 2026-08-20).
    public static List<Voucher> selectByMemberIdsAndDefinitionCodePrefixes(Set<Id> memberIds, Set<String> codePrefixes){
        return getInstance().selectByMemberIdsAndDefinitionCodePrefixes(memberIds, codePrefixes);
    }

    public class VoucherSelectorImpl implements IVoucherSelector{
        public List<Voucher> selectVoucherByAccountId(Id accountId){
            return [SELECT Id, 
                            Contact.Account.Name, 
                            VoucherDefinition.Name, 
                            VoucherDefinition.Description, 
                            VoucherCode,
                            EffectiveDate, 
                            ExpirationDate ,
                            Status,
                            RedeemedDate__c,
                            RedeemedProperty__c,
                            RedeemedProperty__r.Name
                            
                    FROM Voucher 
                    WHERE Contact.AccountId =:accountId
                    ORDER BY Status 
            ];
        }
        public List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
            return [SELECT Id, 
                            Contact.Account.Name, 
                            VoucherDefinition.Name, 
                            VoucherDefinition.Description, 
                            VoucherCode,
                            EffectiveDate, 
                            ExpirationDate ,
                            Status,
                            RedeemedDate__c,
                            RedeemedProperty__c,
                            RedeemedProperty__r.Name
                    FROM Voucher 
                    WHERE VoucherCode =:voucherNumber
                    ORDER BY Status 
            ];
        }
        //Modified by DigitalAlchemy on 2026/07/22 -- defence-in-depth guard: strip null/blank Ids before
        //the query so 'WHERE Reservation__c IN (null)' can never be built — that clause matches every
        //Voucher with a blank Reservation__c lookup org-wide.
        public List<Voucher> selectVoucherByReservationIds(Set<Id> reservationIds){
            Set<Id> validReservationIds = new Set<Id>();
            if(reservationIds != null){
                for(Id reservationId : reservationIds){
                    if(reservationId != null){
                        validReservationIds.add(reservationId);
                    }
                }
            }
            if(validReservationIds.isEmpty()){
                return new List<Voucher>();
            }
            return [SELECT Id ,Status, CancellationReason__c FROM Voucher WHERE Reservation__c in:validReservationIds];
        }
        public List<Voucher> selectVoucherByMemberIds(Set<Id> memberIds){
            return [SELECT Id ,Status, CancellationReason__c FROM Voucher WHERE LoyaltyProgramMemberId in:memberIds and Status in ('Issued','Reserved') ];
        }
        public List<VoucherVerification__c> selectActiveVoucherVerification(Id voucherId){
            Datetime NOW = System.Now();
            return [SELECT  Id, 
                            Voucher__c, 
                            Status__c, 
                            VerifyCode__c, 
                            VerifyCount__c,
                            IssuedDateTime__c,
                            ExpireDateTime__c,
                            Voucher__r.Reservation__c,
                            Voucher__r.Reservation__r.Id,
                            Voucher__r.Reservation__r.Property__c
                    FROM VoucherVerification__c 
                    WHERE   Voucher__c  =:voucherId and 
                            Status__c   = 'Issued' and 
                            VerifyCount__c < 10
                    ORDER BY ExpireDateTime__c DESC
            ];
        }

        public List<VoucherDefinition> selectVoucherDefinitionByIds(Set<Id> voucherDefinitionIds){
            if (voucherDefinitionIds == null || voucherDefinitionIds.isEmpty()) return new List<VoucherDefinition>();
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject('VoucherDefinition');
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ' FROM VoucherDefinition WHERE Id IN :voucherDefinitionIds';
            return Database.query(query);
        }

        public Voucher selectVoucherById(Id voucherId){
            //Modified by Nttdata Carey yan on 2026/04/30 -- Added Status
            //Modified by Nttdata Carey yan on 2026/10/30 -- Added VoucherDefinitionId VoucherDefinitionId.Participating_Hotel_Scope__c Reservation__r.Id
            List<Voucher> vouchers = [SELECT Id, ContactId,Contact.Email, Status, VoucherDefinitionId, VoucherDefinition.Participating_Hotel_Scope__c,Reservation__r.Id
                                        FROM Voucher
                                        WHERE id =:voucherId ];
            if(!vouchers.isEmpty()) return vouchers.get(0);
            return new Voucher();
        }
        // Returns a single VoucherDefinition by Name, or null if not found.
        public VoucherDefinition selectVoucherDefinitionByName(String name){
            List<VoucherDefinition> defs = [
                SELECT Id, Name, EffectiveDate, ExpirationDate, CodePrefix
                FROM VoucherDefinition
                WHERE Name = :name
                LIMIT 1
            ];
            return defs.isEmpty() ? null : defs[0];
        }
        // Returns a single VoucherDefinition by CodePrefix, or null if not found.
        // Preferred over selectVoucherDefinitionByName for VISA lookups (2026-08-20):
        // CodePrefix is stamped into every generated Voucher.VoucherCode and does not
        // drift between orgs the way the admin-editable Name does.
        public VoucherDefinition selectVoucherDefinitionByCodePrefix(String codePrefix){
            List<VoucherDefinition> defs = [
                SELECT Id, Name, EffectiveDate, ExpirationDate, CodePrefix
                FROM VoucherDefinition
                WHERE CodePrefix = :codePrefix
                LIMIT 1
            ];
            return defs.isEmpty() ? null : defs[0];
        }
        // Counts non-cancelled, non-expired Vouchers issued against a given VoucherDefinition.
        public Integer countIssuedByDefinitionId(Id definitionId){
            AggregateResult[] results = [
                SELECT COUNT(Id) cnt
                FROM Voucher
                WHERE VoucherDefinitionId = :definitionId
                AND   Status NOT IN (:VoucherConstants.STATUS_CANCELLED, :VoucherConstants.STATUS_EXPIRED)
            ];
            return results.isEmpty() ? 0 : (Integer) results[0].get('cnt');
        }
        // Returns a QueryLocator for VoucherExpirationBatch — Issued/Reserved vouchers past their ExpirationDate.
        // LoyaltyProgramMember.Id != null excludes orphaned vouchers whose Member was deleted;
        // Salesforce Loyalty Management rejects DML updates on vouchers with a dangling LPM reference.
        public Database.QueryLocator selectVouchersForExpiration(){
            return Database.getQueryLocator([
                SELECT Id, Status
                FROM Voucher
                WHERE Status IN (:VoucherConstants.STATUS_ISSUED, :VoucherConstants.STATUS_RESERVED)
                AND ExpirationDate <= TODAY
                AND LoyaltyProgramMember.Id != null
            ]);
        }
        // Non-cancelled vouchers for the given members and definition code prefixes,
        // newest first so callers can keep the most recent voucher per member.
        public List<Voucher> selectByMemberIdsAndDefinitionCodePrefixes(Set<Id> memberIds, Set<String> codePrefixes){
            if (memberIds == null || memberIds.isEmpty()) return new List<Voucher>();
            return [
                SELECT Id, LoyaltyProgramMemberId, VoucherDefinition.Name, Status, CreatedDate
                FROM Voucher
                WHERE LoyaltyProgramMemberId IN :memberIds
                AND   VoucherDefinition.CodePrefix IN :codePrefixes
                AND   Status != :VoucherConstants.STATUS_CANCELLED
                ORDER BY CreatedDate DESC
            ];
        }
    }
}
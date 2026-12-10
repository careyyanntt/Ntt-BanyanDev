/**
 * Selector class centralising all SOQL for LoyaltyProgramMember and related Loyalty objects.
 * Implements the interface + getInstance/setInstance factory to support test mock injection.
 *
 * This service can be called by:
 * - CustomerMembershipDetail
 * - TierCalculationService
 * - LoyaltyMemberTierTriggerHandler
 * - EnrollmentUtils
 *
 * Key Features:
 * - Single source of truth for all LoyaltyProgramMember, LoyaltyMemberTier, LoyaltyTier SOQL
 * - Mock-injectable via ILoyaltyMembershipSelector for unit tests
 *
 * @group Loyalty
 *
 * History:
 * 2026-06-23: DigitalAlchemy
 * Added FastTrackEligible__c and FastTrackExpiryDate__c to the three LPM query methods.
 * Added FastTrackThreshold__c to selectLoyaltyTierWithBANYAN and selectLoyaltyTierByIds.
 *
 * 2026-06-24: DigitalAlchemy
 * Merged NTT updates: WMPRongxingEndDate__c on selectByContactIds; ReasonForChange/TierChangeDate__c/
 * TierAPIName__c/PreviousTierAPIName__c/ExpectedTierExpirationDate__c on selectLoyaltyMemberTier;
 * AlternativeFirstName__c/AlternativeLastName__c on selectByEmail and selectByPhone;
 * RegisterSource__c/RegisterProperty__c on selectByMemberId.
 *
 * 2026-07-07: DigitalAlchemy
 * Added ReasonForChange to the Loyalty_Member_Tier subquery of selectLoyaltyProgramMemberByContactIds —
 * required by the VISA VIP A status-match guard in LoyaltyMembershipService.TierCalculation.
 *
 * 2026-07-10: DigitalAlchemy
 * Added selectMembersWithExpiredVisaBenefits QueryLocator for VisaTagRemovalBatch — expired Visa
 * partner tags (BG demo feedback: removed 1 year after tagging) and lapsed, unconsumed VIPB
 * fast-track flags (stale-flag cleanup previously listed as a known limitation).
 *
 * 2026-07-14: DigitalAlchemy
 * Added LoyaltyTier.SequenceNumber to selectLoyaltyMemberTiers — VisaCardholderBatch stamps the
 * VIPB fast-track flag on existing members only when their current tier is Tier 1 (per BG).
 *
 * 2026-07-22: DigitalAlchemy
 * Added Tag__c and TagExpiryDate__c to selectLoyaltyProgramMember(contactId) — Employee Portal
 * UAT flagged the Visa partner tag never reached the portal; this is the query backing
 * CustomerMembershipDetail.getGuestMemberDetail, which the membershipDetail LWC wires to.
 *
 * 2026-07-27: DigitalAlchemy
 * Added ORDER BY CreatedDate DESC, Id DESC to selectMemberByEmail and selectMemberByPhone —
 * both were unordered, so a guest with duplicate LoyaltyProgramMember records got whichever
 * one SOQL happened to return first, not the most recent. Id DESC breaks ties between records
 * created in the same instant. Part of the Member Portal self-registration duplicate-member
 * fix (Weber-approved design, "latest record first").
 *
 * 2026-08-06: DigitalAlchemy
 * Excluded WB10-prefixed MembershipNumber records from getEnrollmentByPropertyMTD — WB10 is the
 * legacy WeChat Mini Program data-migration batch (Weber-confirmed); those backfilled members
 * were inflating the Property Member Enrolment (MTD) chart under whichever hotel they were
 * migrated to, while genuine new WeChat-channel enrollments (non-WB10) must remain visible.
 *
 * 2026-08-10: DigitalAlchemy
 * Extended the same WB10-prefixed MembershipNumber exclusion to countNumberOfEnrolByProperty —
 * Weber flagged the Employee Portal's "Property Signups MTD"/"YTD" widgets (EmployeeWidgetController)
 * still counted legacy WeChat migration members, inconsistent with the property enrolment charts.
 *
 */
public without sharing class LoyaltyMembershipSelector {
    public static final String WITH_BANYAN = 'withBanyan';
    public interface ILoyaltyMembershipSelector {
        LoyaltyProgramMember        selectLoyaltyProgramMemberFromAccountId(Id accountId);
        LoyaltyProgramMember        selectLoyaltyProgramMember(Id contactId);
        List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByIds(Set<Id> memberIds);
        List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds);
        List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds);
        LoyaltyProgramMember        selectLoyaltyProgramMemberByMemberId(Id memberId);
        LoyaltyMemberTier           selectLoyaltyMemberTier(Id loyaltyMemberId);
        LoyaltyProgram              selectLoyaltyProgram(String programName);

        List<LoyaltyProgramMember>  selectReservationMember(String firstName, String lastName,String email);
        List<LoyaltyProgramMember>  selectMemberByName(String firstName, String lastName);
        List<LoyaltyProgramMember>  selectMemberByEmail(String email);
        List<LoyaltyProgramMember>  selectMemberByPhone(String phone);
        List<LoyaltyProgramMember>  selectMemberByMemberId(String memberId);

        List<LoyaltyProgramMember>  selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate);
        List<AggregateResult>       countNumberOfEnrolByProperty(String propertyId, Date sinceDate);

        List<AggregateResult>       getEnrollmentByPropertyMTD(Integer limitNumber, String region);

        List<Voucher>               selectVoucherByAccountId(Id accountId);
        List<Voucher>               selectAvailableVoucherByAccountId(Id accountId);
        List<Voucher>               searchVoucherByVoucherNumber(String voucherNumber);
        List<VoucherDefinition>     selectVoucherDefinitionByName(Set<String> voucherByNames);
        List<LoyaltyTier>           selectLoyaltyTierWithBANYAN();
        List<LoyaltyTier>           selectLoyaltyTierByIds(Set<Id> tierIds);
        List<MemberBenefit>         selectMemberBenefit(Id accountId);

        List<LoyaltyTierBenefit>    selectAllTierBenefit();
        List<LoyaltyTierBenefit>    selectEligibleTierBenefit(Set<Id> tierIds);
        List<BenefitFacility__c>    selectBenefitFacility(Set<Id> benefitIds);
        Integer                     getLatestMembershipNumber();
        Map<Id, LoyaltyMemberTier>  selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds);
        List<LoyaltyMemberTier>     selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds);

        List<JournalType>           selectJournalType(Set<String> journalTypes);
        List<JournalSubType>        selectJournalSubType(Set<String> journalSubTypes);

        Database.QueryLocator       selectMembersWithExpiredVisaBenefits();
    }

    @TestVisible
    private static ILoyaltyMembershipSelector instance;
    public static ILoyaltyMembershipSelector getInstance(){
        if(LoyaltyMembershipSelector.instance == null)  setInstance(new LoyaltyMembershipSelectorImpl());
        return LoyaltyMembershipSelector.instance;
    }
    public static void setInstance(ILoyaltyMembershipSelector thisInstance){
        LoyaltyMembershipSelector.instance = thisInstance;
    }
    public LoyaltyMembershipSelector() {}
    public static LoyaltyProgramMember        selectLoyaltyProgramMemberFromAccountId(Id accountId){
        return getInstance().selectLoyaltyProgramMemberFromAccountId(accountId);
    }
    public static LoyaltyProgramMember selectLoyaltyProgramMember (Id contactId){
        return getInstance().selectLoyaltyProgramMember(contactId);
    }
    public static List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByIds(Set<Id> memberIds){
        return getInstance().selectLoyaltyProgramMemberByIds(memberIds);
    }
    public static List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds){
        return getInstance().selectLoyaltyProgramMemberByContactIds(contactIds);
    }
    public static List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds){
        return getInstance().selectLoyaltyProgramMemberByAccountIds(accountIds);
    }
    public static LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId){
        return getInstance().selectLoyaltyProgramMemberByMemberId(memberId);
    }
    public static LoyaltyMemberTier selectLoyaltyMemberTier(Id loyaltyMemberId){
        return getInstance().selectLoyaltyMemberTier(loyaltyMemberId);
    }
    public static LoyaltyProgram              selectLoyaltyProgram(String programName){
        return getInstance().selectLoyaltyProgram(programName);
    }
    public static List<LoyaltyProgramMember>  selectReservationMember(String firstName, String lastName,String email){
        return getInstance().selectReservationMember(firstName, lastName,email);
    }
    public static List<LoyaltyProgramMember>  selectMemberByName(String firstName, String lastName){
        return getInstance().selectMemberByName(firstName,lastName);
    }
    public static List<LoyaltyProgramMember>  selectMemberByEmail(String email){
        return getInstance().selectMemberByEmail(email);
    }
    public static List<LoyaltyProgramMember>  selectMemberByPhone(String phone){
        return getInstance().selectMemberByPhone(phone);
    }
    public static List<LoyaltyProgramMember>  selectMemberByMemberId(String memberId){
        return getInstance().selectMemberByMemberId(memberId);
    }
    public static List<LoyaltyProgramMember>  selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate){
        return getInstance().selectMemberEnrolByPropertyAndDate(propertyId,sinceDate);
    }
    public static List<AggregateResult>       countNumberOfEnrolByProperty(String propertyId, Date sinceDate){
        return getInstance().countNumberOfEnrolByProperty(propertyId, sinceDate);
    }
    public static List<AggregateResult> getEnrollmentByPropertyMTD(Integer limitNumber, String region){
        return getInstance().getEnrollmentByPropertyMTD(limitNumber, region);
    }
    public static List<Voucher> selectVoucherByAccountId(Id accountId){
        return getInstance().selectVoucherByAccountId(accountId);
    }
    public static List<Voucher> selectAvailableVoucherByAccountId(Id accountId){
        return getInstance().selectAvailableVoucherByAccountId(accountId);
    }
    public static List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
        return getInstance().searchVoucherByVoucherNumber(voucherNumber);
    }
    public static List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames){
        return getInstance().selectVoucherDefinitionByName(voucherByNames);
    }
    public static List<LoyaltyTier> selectLoyaltyTierWithBANYAN(){
        return getInstance().selectLoyaltyTierWithBANYAN();
    }
    public static List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds){
        return getInstance().selectLoyaltyTierByIds(tierIds);
    }
    public static List<MemberBenefit> selectMemberBenefit(Id accountId){
        return getInstance().selectMemberBenefit(accountId);
    }
    public static List<LoyaltyTierBenefit>    selectAllTierBenefit(){
        return getInstance().selectAllTierBenefit();
    }
    public static List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds){
        return getInstance().selectEligibleTierBenefit(tierIds);
    }

    public static Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds){
        return getInstance().selectLoyaltyMemberTierByMemberId(loyaltyProgramMemberIds);
    }
    public static List<LoyaltyMemberTier> selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds){
        return getInstance().selectLoyaltyMemberTiers(loyaltyProgramMemberIds);
    }
    public static List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds){
        return getInstance().selectBenefitFacility(benefitIds);
    }

    public static Integer getLatestMembershipNumber(){
        return getInstance().getLatestMembershipNumber();
    }
    public static List<JournalType> selectJournalType(Set<String> journalTypes){
        return getInstance().selectJournalType(journalTypes);
    }
    public static List<JournalSubType> selectJournalSubType(Set<String> journalSubTypes){
        return getInstance().selectJournalSubType(journalSubTypes);
    }
    // QueryLocator for VisaTagRemovalBatch — members whose Visa partner tag has expired
    // (BG demo feedback: tags removed 1 year after tagging) OR whose VIPB fast-track
    // window lapsed without a tier upgrade (stale-flag cleanup, TD §19). Added 2026-07-10.
    public static Database.QueryLocator selectMembersWithExpiredVisaBenefits(){
        return getInstance().selectMembersWithExpiredVisaBenefits();
    }

    public class LoyaltyMembershipSelectorImpl implements ILoyaltyMembershipSelector{
        //Returns the LoyaltyProgramMember for a given Account Id
        public LoyaltyProgramMember selectLoyaltyProgramMemberFromAccountId(Id accountId){
            List<LoyaltyProgramMember> members = [SELECT Id,
                                                            MembershipNumber,
                                                            MemberStatus,
                                                            EnrollmentDate,
                                                            Program.Name,
                                                            MemberType,
                                                            EnrollmentChannel,
                                                            ContactId ,
                                                            Contact.Account.Name,
                                                            (SELECT Id,
                                                                    Name,
                                                                    EffectiveDate,
                                                                    TierExpirationDate,
                                                                    LoyaltyTierId,
                                                                    LoyaltyTier.Name,
                                                                    LoyaltyTier.SequenceNumber,
                                                                    LoyaltyTier.APIName__c  ,
                                                                    LoyaltyTier.PMSMemberType__c
                                                            FROM Loyalty_Member_Tier)
                                                    FROM LoyaltyProgramMember
                                                    WHERE Contact.AccountId=:accountId];
            if(!members.isEmpty()) return members.get(0);
            return new LoyaltyProgramMember();
        }

        //Returns the LoyaltyProgramMember for a given Contact Id
        public LoyaltyProgramMember selectLoyaltyProgramMember(Id contactId){
            List<LoyaltyProgramMember> members = [SELECT Id,
                                                            MembershipNumber,
                                                            MemberStatus,
                                                            EnrollmentDate,
                                                            Program.Name,
                                                            MemberType,
                                                            EnrollmentChannel,
                                                            ContactId ,
                                                            Contact.AccountId,
                                                            Contact.Account.Name,
                                                            FastTrackEligible__c,
                                                            FastTrackExpiryDate__c,
                                                            Tag__c,
                                                            TagExpiryDate__c,
                                                            (SELECT Id,
                                                                    Name,
                                                                    EffectiveDate,
                                                                    TierExpirationDate,
                                                                    LoyaltyTier.Name,
                                                                    LoyaltyTier.SequenceNumber,
                                                                    LoyaltyTier.APIName__c
                                                            FROM Loyalty_Member_Tier)
                                                    FROM LoyaltyProgramMember
                                                    WHERE ContactId=:contactId];
            if(!members.isEmpty()) return members.get(0);
            return new LoyaltyProgramMember();
        }

        //Returns LoyaltyProgramMembers for a set of member record Ids
        public List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByIds(Set<Id> memberIds){
            return [SELECT Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            Program.Name,
                            MemberType,
                            EnrollmentChannel,
                            ContactId ,
                            Contact.AccountId,
                            Contact.Account.Name,
                            FastTrackEligible__c,
                            FastTrackExpiryDate__c,
                            (SELECT Id,
                                    Name,
                                    EffectiveDate,
                                    TierExpirationDate,
                                    LoyaltyTier.Name,
                                    LoyaltyTier.SequenceNumber,
                                    LoyaltyTier.APIName__c
                            FROM Loyalty_Member_Tier)
                            FROM LoyaltyProgramMember
                            WHERE Id in:memberIds];
        }

        //Returns LoyaltyProgramMembers for a set of Contact Ids
        public List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByContactIds(Set<Id> contactIds){
            return [SELECT Id,
                                                            MembershipNumber,
                                                            MemberStatus,
                                                            EnrollmentDate,
                                                            Program.Name,
                                                            MemberType,
                                                            EnrollmentChannel,
                                                            ContactId ,
                                                            Contact.AccountId,
                                                            Contact.Account.Name,
                                                            Contact.Account.WMPRongxingEndDate__c,
                                                            FastTrackEligible__c,
                                                            FastTrackExpiryDate__c,
                                                            (SELECT Id,
                                                                    Name,
                                                                    EffectiveDate,
                                                                    TierExpirationDate,
                                                                    ReasonForChange,
                                                                    LoyaltyTier.Name,
                                                                    LoyaltyTier.SequenceNumber,
                                                                    LoyaltyTier.APIName__c
                                                            FROM Loyalty_Member_Tier)
                                                    FROM LoyaltyProgramMember
                                                    WHERE ContactId in:contactIds];
        }

        //Returns LoyaltyProgramMembers for a set of Account Ids
        public List<LoyaltyProgramMember>  selectLoyaltyProgramMemberByAccountIds(Set<Id> accountIds){
            return [SELECT Id,
                                                            MembershipNumber,
                                                            MemberStatus,
                                                            EnrollmentDate,
                                                            Program.Name,
                                                            MemberType,
                                                            EnrollmentChannel,
                                                            ContactId ,
                                                            Contact.AccountId,
                                                            Contact.Account.Name,
                                                            (SELECT Id,
                                                                    Name,
                                                                    EffectiveDate,
                                                                    TierExpirationDate,
                                                                    LoyaltyTier.Name,
                                                                    LoyaltyTier.SequenceNumber,
                                                                    LoyaltyTier.APIName__c
                                                            FROM Loyalty_Member_Tier)
                                                    FROM LoyaltyProgramMember
                                                    WHERE Contact.AccountId in:accountIds];
        }

        //Returns a single LoyaltyProgramMember by its record Id
        public LoyaltyProgramMember selectLoyaltyProgramMemberByMemberId(Id memberId){
            List<LoyaltyProgramMember> members = [SELECT Id,
                                                            MembershipNumber,
                                                            MemberStatus,
                                                            EnrollmentDate,
                                                            Program.Name,
                                                            MemberType,
                                                            EnrollmentChannel,
                                                            ContactId ,
                                                            Contact.AccountId,
                                                            Contact.Account.Name,
                                                            Contact.Email,
                                                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                                                    FROM LoyaltyProgramMember
                                                    WHERE Id=:memberId];
            if(!members.isEmpty()) return members.get(0);
            return new LoyaltyProgramMember();
        }

        //Returns the active LoyaltyMemberTier for a given loyalty member record Id
        public LoyaltyMemberTier selectLoyaltyMemberTier(Id loyaltyMemberId){
            //Modified by Nttdata Carey yan on 2026/04/29 -- Added ReasonForChange,TierChangeDate__c,TierAPIName__c,PreviousTierAPIName__c,ExpectedTierExpirationDate__c
            List<LoyaltyMemberTier> membertiers = [SELECT Id, LoyaltyMemberId, Name, EffectiveDate, TierExpirationDate, ReasonForChange, TierChangeDate__c, TierAPIName__c, PreviousTierAPIName__c, ExpectedTierExpirationDate__c FROM LoyaltyMemberTier WHERE LoyaltyMemberId=:loyaltyMemberId];
            if(!membertiers.isEmpty()) return membertiers.get(0);
            return new LoyaltyMemberTier();
        }

        //Returns the LoyaltyProgram matching the given program name
        public LoyaltyProgram selectLoyaltyProgram(String programName){
            List<LoyaltyProgram> programs = [SELECT Id, Name FROM LoyaltyProgram WHERE Name =:programName];
            if(!programs.isEmpty()) return programs.get(0);
            return new LoyaltyProgram();
        }

        //Returns members matching the given first name, last name, and email (used for reservation look-up)
        public List<LoyaltyProgramMember>  selectReservationMember(String firstName, String lastName,String email){
            return [SELECT Id, MembershipNumber, MemberStatus, ContactId, Contact.AccountId
                    FROM LoyaltyProgramMember
                    WHERE Contact.FirstName =:firstName and
                            Contact.LastName =:lastName and
                            Contact.Email =:email ];
        }

        //Returns members matching the given name; supports partial/fuzzy search on first or last name
        public List<LoyaltyProgramMember>  selectMemberByName(String firstName, String lastName){
            String fuzzyFirstName = '%'+firstName?.trim()+'%';
            String fuzzyLastName = '%'+lastName?.trim()+'%';
            if(firstName == null){
                return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE Contact.Account.LastName LIKE:fuzzyLastName limit 1000 ];
            }else if(lastName == null){
                return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE Contact.Account.FirstName LIKE:fuzzyFirstName  limit 1000 ];
            }
            return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE Contact.Account.FirstName LIKE:fuzzyFirstName and Contact.Account.LastName LIKE:fuzzyLastName limit 1000];
        }

        //Returns members matching the given email address
        public List<LoyaltyProgramMember>  selectMemberByEmail(String email){
            return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.AlternativeFirstName__c,
                            Contact.Account.AlternativeLastName__c,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE Contact.Account.PersonEmail=:email
                    ORDER BY CreatedDate DESC, Id DESC ];
        }

        //Returns members matching the given mobile phone number
        public List<LoyaltyProgramMember>  selectMemberByPhone(String phone){
            return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.AlternativeFirstName__c,
                            Contact.Account.AlternativeLastName__c,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE Contact.Account.PersonMobilePhone=:phone
                    ORDER BY CreatedDate DESC, Id DESC ];
        }

        //Returns members matching the given membership number
        public List<LoyaltyProgramMember>  selectMemberByMemberId(String memberId){
            return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            RegisterSource__c,
                            RegisterProperty__c,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE MembershipNumber=:memberId ];
        }

        //Returns members enrolled at a specific property on or after the given date
        public List<LoyaltyProgramMember>  selectMemberEnrolByPropertyAndDate(String propertyId, Date sinceDate){
            return [SELECT  Id,
                            MembershipNumber,
                            MemberStatus,
                            EnrollmentDate,
                            ContactId,
                            Contact.AccountId,
                            Contact.Account.Name,
                            Contact.Account.PersonTitle,
                            Contact.Account.FirstName,
                            Contact.Account.LastName,
                            Contact.Account.PersonEmail,
                            Contact.Account.PersonMobilePhone,
                            Contact.Account.BillingCountry,
                            Contact.Account.Guest_Id_PMS__pc,
                            (SELECT Id, Name  FROM Loyalty_Member_Tier)
                    FROM LoyaltyProgramMember
                    WHERE   RegisterProperty__r.Hotel_Id__c =:propertyId and
                            EnrollmentDate >=:sinceDate
                    ];
        }

        //Returns aggregate enrollment count per property since the given date
        public List<AggregateResult> countNumberOfEnrolByProperty(String propertyId,Date sinceDate){
            if(propertyId != null) return [SELECT count(Id) total FROM LoyaltyProgramMember WHERE RegisterProperty__r.Hotel_Id__c =:propertyId and RegisterDate__c >=:sinceDate and (NOT MembershipNumber LIKE 'WB10%') and MemberStatus ='Active'];
            return [SELECT count(Id) total FROM LoyaltyProgramMember WHERE RegisterDate__c >=:sinceDate and (NOT MembershipNumber LIKE 'WB10%') and MemberStatus ='Active'];
        }

        //Returns enrollment count grouped by property for the current month, ordered by count descending
        public List<AggregateResult> getEnrollmentByPropertyMTD(Integer limitNumber, String region){
            String query = 'SELECT RegisterProperty__r.Name hotelName, Count(Id) total ' +
                           'FROM LoyaltyProgramMember ' +
                           'WHERE EnrollmentDate = THIS_MONTH ' +
                           'AND (NOT MembershipNumber LIKE \'WB10%\') ' +
                           'AND MemberStatus = \'Active\' ';
            
            if (String.isNotBlank(region) && region != 'All') {
                query += 'AND RegisterProperty__r.Region_Code__c = :region ';
            }
            
            query += 'GROUP BY RegisterProperty__r.Name ' +
                     'ORDER BY Count(Id) DESC ' +
                     'LIMIT :limitNumber';
                     
            return Database.query(query);
        }

        //Returns all vouchers linked to the given account (Banyan hotel vouchers only)
        public List<Voucher> selectVoucherByAccountId(Id accountId){
            return [SELECT Id,
                            Contact.Account.Name,
                            VoucherDefinition.Name,
                            VoucherDefinition.Description,
                            VoucherCode,
                            EffectiveDate,
                            ExpirationDate ,
                            Status
                    FROM Voucher
                    WHERE Contact.AccountId =:accountId and MyHotelVoucher__c = true
                    ORDER BY Status
            ];
        }

        //Returns only Issued (available) vouchers for the given account
        public List<Voucher> selectAvailableVoucherByAccountId(Id accountId){
            return [SELECT Id,
                            Contact.Account.Name,
                            VoucherDefinition.Name,
                            VoucherDefinition.Description,
                            VoucherCode,
                            EffectiveDate,
                            ExpirationDate ,
                            Status
                    FROM Voucher
                    WHERE Contact.AccountId =:accountId and Status = 'Issued'
                    ORDER BY Status
            ];
        }

        //Returns a voucher matching the given voucher code
        public List<Voucher> searchVoucherByVoucherNumber(String voucherNumber){
            return [SELECT Id,
                            Contact.Account.Name,
                            VoucherDefinition.Name,
                            VoucherDefinition.Description,
                            VoucherCode,
                            EffectiveDate,
                            ExpirationDate ,
                            Status
                    FROM Voucher
                    WHERE VoucherCode =:voucherNumber
                    ORDER BY Status
            ];
        }

        //Returns active VoucherDefinitions matching the given set of names
        public List<VoucherDefinition> selectVoucherDefinitionByName(Set<String> voucherByNames){
            return [SELECT  Id,
                            Name,
                            Type,
                            IsActive,
                            LoyaltyProgramId
                    FROM VoucherDefinition
                    WHERE   isActive = true and
                            Name in :voucherByNames
            ];
        }

        //Returns all LoyaltyTiers under the withBanyan program, ordered by sequence
        public List<LoyaltyTier> selectLoyaltyTierWithBANYAN(){
            return [SELECT  Id,
                            LoyaltyTierGroup.LoyaltyProgram.Name,
                            LoyaltyTierGroup.LoyaltyProgram.Description,
                            Name,
                            Description,
                            APIName__c,
                            SequenceNumber,
                            MinimumSpend__c,
                            MinimumStay__c,
                            PMSMemberType__c,
                            FastTrackThreshold__c
                    FROM LoyaltyTier
                    WHERE LoyaltyTierGroup.LoyaltyProgram.Name =:WITH_BANYAN
                    ORDER BY SequenceNumber ASC];
        }

        //Returns LoyaltyTiers for a given set of tier record Ids
        public List<LoyaltyTier> selectLoyaltyTierByIds(Set<Id> tierIds){
            return [SELECT  Id,
                            LoyaltyTierGroup.LoyaltyProgram.Name,
                            LoyaltyTierGroup.LoyaltyProgram.Description,
                            Name,
                            Description,
                            APIName__c,
                            SequenceNumber,
                            MinimumSpend__c,
                            MinimumStay__c,
                            PMSMemberType__c,
                            FastTrackThreshold__c
                    FROM LoyaltyTier
                    WHERE Id in:tierIds];
        }

        //Returns active MemberBenefits in NewPendingProcessing status for the given account
        public List<MemberBenefit> selectMemberBenefit(Id accountId){
            String STATUS = 'NewPendingProcessing';
            return [SELECT  Id,
                            Name,
                            MemberId,
                            BenefitId,
                            AccountId,
                            ContactId,
                            StartDate,
                            EndDate,
                            Status,
                            SourceType,
                            PrimaryRefObjectRecord,
                            PrimaryRefObjectRecordTitle,
                            Description
                    FROM MemberBenefit
                    WHERE   Status =:STATUS AND
                            Contact.AccountId =:accountId
                    ];
        }

        //Returns all LoyaltyTierBenefits under the withBanyan program
        public List<LoyaltyTierBenefit> selectAllTierBenefit(){
            return [SELECT Id,
                            Name,
                            LoyaltyTierId,
                            BenefitId,
                            Benefit.NoOfVoucherProcessBy__c,
                            Benefit.NoOfVoucherType__c,
                            Benefit.NoOfVoucherFixed__c,
                            Benefit.IssueBy__c,
                            Benefit.VoucherName__c,
                            NoOfVouchers__c
                    FROM LoyaltyTierBenefit
                    WHERE Benefit.BenefitType.LoyaltyProgram.Name = :WITH_BANYAN
            ];
        }

        //Returns LoyaltyTierBenefits for a given set of tier Ids
        public List<LoyaltyTierBenefit> selectEligibleTierBenefit(Set<Id> tierIds){
            return [SELECT Id,
                            Name,
                            LoyaltyTierId,
                            BenefitId,
                            Benefit.NoOfVoucherProcessBy__c,
                            Benefit.NoOfVoucherType__c,
                            Benefit.NoOfVoucherFixed__c,
                            Benefit.IssueBy__c,
                            Benefit.VoucherName__c,
                            NoOfVouchers__c
                    FROM LoyaltyTierBenefit
                    WHERE LoyaltyTierId in:tierIds
            ];
        }

        //Returns BenefitFacility records for a given set of benefit Ids
        public List<BenefitFacility__c> selectBenefitFacility(Set<Id> benefitIds){
            return [SELECT  Id,
                            Name,
                            Benefit__c,
                            FacilityName__c
                    FROM BenefitFacility__c
                    WHERE Benefit__c in :benefitIds ];
        }

        //Returns a map of LoyaltyProgramMember Id to their current LoyaltyMemberTier
        public Map<Id, LoyaltyMemberTier> selectLoyaltyMemberTierByMemberId(Set<Id> loyaltyProgramMemberIds){
            List<LoyaltyMemberTier> memberTiers = selectLoyaltyMemberTiers(loyaltyProgramMemberIds);
            Map<Id, LoyaltyMemberTier> memberTierByMemberId = new Map<Id, LoyaltyMemberTier>();
            for(LoyaltyMemberTier memberTier: memberTiers){
                memberTierByMemberId.put(memberTier.LoyaltyMemberId, memberTier);
            }
            return memberTierByMemberId;
        }

        //Returns LoyaltyMemberTier records for a given set of LoyaltyProgramMember Ids
        public List<LoyaltyMemberTier> selectLoyaltyMemberTiers(Set<Id> loyaltyProgramMemberIds){
            return [SELECT Id,
                            LoyaltyMemberId,
                            LoyaltyTierId,
                            LoyaltyTier.SequenceNumber
                    FROM LoyaltyMemberTier
                    WHERE LoyaltyMemberID in :loyaltyProgramMemberIds

            ];
        }

        // Deprecated 2026-07-20 (DigitalAlchemy): unlocked read-then-increment, the root
        // cause of the duplicate-MembershipNumber defect in docs/rca/pms-enrollment-duplicate-lpm-rca.md.
        // No longer called by LoyaltyMembershipService.constructLoyaltyProgramMember, which
        // now uses SequenceNumberSelector.reserveNextBlock instead. Left in place (not
        // deleted) only because several test mocks subclass LoyaltyMembershipSelectorImpl
        // and override it; do not call this from new production code.
        //Returns the next available membership number based on the current year prefix
        public Integer getLatestMembershipNumber(){
            String prefix = 'WB'+String.valueOf(System.Today().year()).substring(2)+'0';
            String prefixQuery = prefix+'%';
            Integer nextNumber = 1;
            List<LoyaltyProgramMember> members = [SELECT Id, MembershipNumber FROM LoyaltyProgramMember WHERE MembershipNumber like:prefixQuery Order by MembershipNumber DESC Limit 1];
            if(!members.isEmpty()){
                LoyaltyProgramMember member = members.get(0);
                String currentNumber = member.MembershipNumber.subStringAfter(prefix);
                nextNumber = Integer.valueOf(currentNumber)+1;
            }
            return nextNumber;
        }

        //Returns JournalTypes matching the given set of type names
        public List<JournalType> selectJournalType(Set<String> journalTypes){
            return [SELECT Id, Name, ProcessType, Description FROM JournalType WHERE Name in:journalTypes ];
        }

        //Returns JournalSubTypes matching the given set of subtype names
        public List<JournalSubType> selectJournalSubType(Set<String> journalSubTypes){
            return [SELECT Id, Name, JournalTypeId, Description  FROM JournalSubType WHERE Name in:journalSubTypes ];
        }

        //Returns members whose Visa partner tag has passed its expiry date, plus
        //members whose VIPB fast-track window lapsed without being consumed.
        //INCLUDES requires literal values, so the Visa tag constants are inlined
        //via dynamic SOQL (single quotes escaped) instead of bind variables.
        public Database.QueryLocator selectMembersWithExpiredVisaBenefits(){
            String query = 'SELECT Id, Tag__c, TagExpiryDate__c, FastTrackEligible__c, FastTrackExpiryDate__c'
                + ' FROM LoyaltyProgramMember'
                + ' WHERE (TagExpiryDate__c <= TODAY'
                + ' AND Tag__c INCLUDES (\''
                + String.escapeSingleQuotes(VisaBatchUploadConstants.TAG_VIPA) + '\', \''
                + String.escapeSingleQuotes(VisaBatchUploadConstants.TAG_VIPB) + '\'))'
                + ' OR (FastTrackEligible__c = true AND FastTrackExpiryDate__c < TODAY)';
            return Database.getQueryLocator(query);
        }
    }
}
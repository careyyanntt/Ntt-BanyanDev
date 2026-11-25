/**
 * Centralises all SOQL queries for the Account object.
 * No service or trigger handler may issue inline SOQL against Account directly — all queries go through this selector.
 *
 * This selector can be called by:
 * - EnrollmentListener
 * - CustomerMembershipDetail
 * - MemberPortalRegistrationHandler
 * - VisaCardholderBatch
 * - GuestManagementService
 *
 * Key Features:
 * - Interface + singleton factory pattern enables test mocking via setInstance()
 * - Dynamic SOQL on full field list via SObjectUtil.getFieldNamesForObject
 * - Includes withBanyanMembership__pr.Id in relationship queries to support compound null-check convention
 *
 * @group AccountManagement
 *
 * History:
 * 2026-06-30: DigitalAlchemy
 * Added selectGuestPMSIdsByPhone overload; added withBanyanMembership__pr.Id to selectAccountByIds
 * and selectPersonAccountByFullNameAndEmail to support compound lookup null-check convention.
 *
 * 2026-07-02: DigitalAlchemy
 * Added lockAccountForUpdate to serialize concurrent enrollment transactions on the same Account.
 *
 * 2026-07-10: DigitalAlchemy
 * selectPersonAccountsByEmails now also selects withBanyanMembership__pr Tag__c, TagExpiryDate__c
 * and CompStayEligible__c — VisaCardholderBatch tags existing members and stamps their comp-stay
 * eligibility per BG demo feedback (existing members get the comp-night voucher without re-enrollment).
 *
 * 2026-07-14: DigitalAlchemy
 * selectPersonAccountsByEmails now also selects withBanyanMembership__pr.MemberStatus —
 * VisaCardholderBatch skips inactive/cancelled/suspended existing members per BG (2026-07-14).
 *
 * 2026-07-15: DigitalAlchemy
 * Reservation guest-matching rework (Weber): added selectMemberByFullNameAndPhone,
 * selectContactPointPhoneWithFullName and selectMemberAccount for the new
 * Phone + FirstName + LastName member match; selectNonMemberAccount and
 * selectNonMemberGuestPMSIds now tie-break duplicates by Account CreatedDate DESC
 * (most recently created account wins) instead of LastModifiedDate.
 *
 * 2026-07-22: DigitalAlchemy
 * selectPersonAccountsByEmails now returns Map<String, List<Account>> instead of
 * Map<String, Account> — the single-value map was silently dropping Accounts when a
 * guest had multiple Person Accounts sharing one email, which let VisaCardholderBatch
 * miss an existing member and create a duplicate. See
 * docs/rca/visa-batch-duplicate-member-multi-account-rca.md.
 *
 * 2026-08-06: DigitalAlchemy
 * selectPersonAccountsByEmails now also selects Description — MemberPortalRegistrationHandler's
 * duplicate-member fix (2026-07-27) started feeding this selector's results into
 * EnrollmentUtils.processMemberEnrollment for existing-account matches, and EnrollmentUtils
 * reads/writes Description on that record; the field was never added when this selector's only
 * caller was VisaCardholderBatch (which doesn't touch Description), so every Member Portal
 * registration matching an existing non-member Account threw System.SObjectException.
 *
 * 2026-08-07: DigitalAlchemy
 * selectPersonAccountsByEmails gained a (Set<String> emails, Boolean useFullFieldSet) overload.
 * The narrow field list only ever covered the one field (Description) that happened to throw —
 * EnrollmentUtils.createNewAccountRecord's clone also silently drops any other unqueried field
 * (phone, address, stay history, etc.) with no exception at all, the same failure mode
 * VisaCardholderBatch hit and fixed on 2026-07-13 via a full-field re-query before
 * EnrollmentUtils. Rather than repeat that per-caller re-query, useFullFieldSet=true builds the
 * query dynamically via SObjectUtil.getFieldNamesForObject, same pattern as
 * selectPersonAccountByFullNameAndEmail. The original 1-arg signature is unchanged and still
 * narrow (useFullFieldSet defaults to false) — VisaCardholderBatch's bulk by-email lookup can
 * return multiple candidate Accounts per email that get immediately discarded, so it stays on
 * the cheap path; RegistrationAccountService.getOrCreateAccount (single-lookup, Member Portal)
 * now opts into the full field set instead.
 *
 * 2026-08-12: DigitalAlchemy
 * Added selectAccountByContactId, returning OwnerId/Owner.UserType — supports
 * RegistrationAccountService.ensureInternalAccountOwner's guard against Accounts whose
 * Owner has drifted to a portal-type user (root cause of OP_WITH_INVALID_USER_TYPE_EXCEPTION
 * on the platform's own post-return User insert during Member Portal self-registration).
 *
 * 2026-08-13: DigitalAlchemy
 * selectAccountByContactId now also selects Owner.UserRoleId. Weber found (confirmed live)
 * that "portal account owner must have a role" is a second, independent Salesforce constraint
 * on portal User creation — an Account owned by a Standard user with no Role assigned fails the
 * same way as a portal-owned Account, just with a different platform error. Explains 2 of the 3
 * previously-unresolved registration failures.
 *
 * 2026-09-05: DigitalAlchemy
 * selectAccountByContactId now also selects Owner.IsActive, so the ownership guard can apply
 * the IsActive leg it was previously missing (AccountOwnerService.isPortalCapableOwner).
 *
 */
public without sharing class AccountSelector {
    public interface IAccountSelector {
        List<Account>   searchCustomer(String searchTerm);
        Account         selectAccountById(Id accountId);
        Account         selectAccountByContactId(Id contactId);
        List<Account>   selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean memberSearch);
        List<Account>   selectNonMemberAccount(Set<Id> accountIds);
        List<Account>   selectMemberAccount(Set<Id> accountIds);
        List<Account>   selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones);
        List<Account>   selectAccountByIds(Set<Id> accountIds);

        List<Contact>  selectMemberByName(String firstName, String lastName);
        List<Contact>  selectMemberByEmail(String email);
        List<Contact>  selectMemberByPhone(String phone);

        List<GuestPMSId__c> selectGuestPMSIds(Id accountId);
        List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds);
        List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> pmsIds);
        List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName);
        List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName);

        List<ContactPointEmail> selectContactPointEmail(Set<String> emails);
        List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName);
        List<ContactPointPhone> selectContactPointPhone(Set<String> phones);
        List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName);
        List<ContactPointPhone> selectContactPointPhoneWithFullName(Set<String> phones, String firstName, String lastName);

        List<Account> selectMemberByMembershipNumber(String memberNumber);
        Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails);
        Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails, Boolean useFullFieldSet);
        void lockAccountForUpdate(Id accountId);

    }
    @TestVisible 
    private static IAccountSelector instance; 
    public static IAccountSelector getInstance(){
        if(AccountSelector.instance == null)  setInstance(new AccountSelectorImpl());
        return AccountSelector.instance;
    }
    public static void setInstance(IAccountSelector thisInstance){
        AccountSelector.instance = thisInstance;
    }
    public AccountSelector() {}
    
    public static List<Account> searchCustomer(String searchTerm){
        return getInstance().searchCustomer(searchTerm);
    }
    public static Account selectAccountById(Id accountId){
        return getInstance().selectAccountById(accountId);
    }
    public static Account selectAccountByContactId(Id contactId){
        return getInstance().selectAccountByContactId(contactId);
    }
    public static List<Account> selectAccountByIds(Set<Id> accountIds){
        return getInstance().selectAccountByIds(accountIds);
    }
    public static List<Account> selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean memberSearch){
        return getInstance().selectPersonAccountByFullNameAndEmail(firstName, lastName, email, memberSearch);
    }
    public static List<Account> selectNonMemberAccount(Set<Id> accountIds){
        return getInstance().selectNonMemberAccount(accountIds);
    }
    public static List<Account> selectMemberAccount(Set<Id> accountIds){
        return getInstance().selectMemberAccount(accountIds);
    }
    public static List<Account> selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones){
        return getInstance().selectMemberByFullNameAndPhone(firstName, lastName, phones);
    }
    public static List<Contact>  selectMemberByName(String firstName, String lastName){
        return getInstance().selectMemberByName(firstName,lastName);
    }
    public static List<Contact>  selectMemberByEmail(String email){
        return getInstance().selectMemberByEmail(email);
    }
    public static List<Contact>  selectMemberByPhone(String phone){
        return getInstance().selectMemberByPhone(phone);
    }
    public static List<GuestPMSId__c> selectGuestPMSIds(Id accountId){
        return getInstance().selectGuestPMSIds(accountId);
    }
    public static List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds){
        return getInstance().selectGuestPMSIds(pmsIds);
    }
    public static List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> pmsIds){
        return getInstance().selectNonMemberGuestPMSIds(pmsIds);
    }
    public static List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName){
        return getInstance().selectGuestPMSIds(pmsIds, email, firstName, lastName);
    }
    public static List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName){
        return getInstance().selectGuestPMSIdsByPhone(pmsIds, phone, firstName, lastName);
    }
    public static List<ContactPointEmail> selectContactPointEmail(Set<String> emails){
        return getInstance().selectContactPointEmail(emails);
    }
    public static List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName){
        return getInstance().selectContactPointEmailWithFirstName(emails, firstName);
    }
    public static List<ContactPointPhone> selectContactPointPhone(Set<String> phones){
        return getInstance().selectContactPointPhone(phones);
    }
    public static List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName){
        return getInstance().selectContactPointPhoneWithLastName(phones, lastName);
    }
    public static List<ContactPointPhone> selectContactPointPhoneWithFullName(Set<String> phones, String firstName, String lastName){
        return getInstance().selectContactPointPhoneWithFullName(phones, firstName, lastName);
    }
    public static List<Account> selectMemberByMembershipNumber(String memberNumber){
        return getInstance().selectMemberByMembershipNumber(memberNumber);
    }
    public static Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails){
        return getInstance().selectPersonAccountsByEmails(emails);
    }
    public static Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails, Boolean useFullFieldSet){
        return getInstance().selectPersonAccountsByEmails(emails, useFullFieldSet);
    }
    public static void lockAccountForUpdate(Id accountId){
        getInstance().lockAccountForUpdate(accountId);
    }


    public class AccountSelectorImpl implements IAccountSelector{
        public List<Account> searchCustomer(String searchTerm){
            if(searchTerm == null || searchTerm == '') return new List<Account>();
            String searchKey = '%' + searchTerm + '%';
            List<Account> customers = [
                SELECT Id, Name, FirstName, LastName, PersonMobilePhone, PersonEmail, Global_Membership_Id__pc
                FROM Account
                WHERE (FirstName =:searchTerm OR LastName =:searchTerm OR
                    PersonMobilePhone =:searchTerm OR PersonEmail =:searchTerm OR
                    Global_Membership_Id__pc =:searchTerm)
                WITH SECURITY_ENFORCED
                LIMIT 50 
            ];
            return customers;
        }

        public Account selectAccountById(Id accountId){
            List<Account> accounts = selectAccountByIds(new Set<Id>{accountId});
            if(!accounts.isEmpty()) return accounts.get(0);
            return new Account();
        }

        // Person Account lookup by its Contact Id — Owner and the three owner-eligibility fields
        // only, for the registration ownership guard (RegistrationAccountService.
        // ensureInternalAccountOwner, which now delegates the test to AccountOwnerService).
        // Owner.IsActive was added 2026-09-05: without it the guard could not tell a deactivated
        // owner from an active one, so a deactivated owner holding a Role passed the check and
        // failed later with INACTIVE_OWNER_OR_USER.
        // Owner.UserRoleId is needed because Salesforce rejects a
        // portal User insert with "portal account owner must have a role" when the Account
        // Owner has no Role — a genuinely separate platform constraint from Owner.UserType,
        // confirmed live via a real portal User insert attempt (2026-08-13). Returns null (not a
        // placeholder record) when no match is found, since callers need to distinguish "no
        // Account" from "Account with no Owner".
        public Account selectAccountByContactId(Id contactId){
            if(contactId == null) return null;
            List<Account> accounts = [
                SELECT Id, OwnerId, Owner.UserType, Owner.UserRoleId, Owner.IsActive
                FROM Account
                WHERE PersonContactId = :contactId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];
            if(!accounts.isEmpty()) return accounts.get(0);
            return null;
        }

        // Dynamic SOQL with withBanyanMembership__pr.Id to support compound lookup null-check convention.
        public List<Account> selectAccountByIds(Set<Id> accountIds){
            if(accountIds == null || accountIds.isEmpty()) return new List<Account>();
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject('Account');
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ', withBanyanMembership__pr.Id';
            query += ' FROM Account WHERE Id IN :accountIds';
            return Database.query(query);
        }

        public List<Account> selectPersonAccountByFullNameAndEmail(String firstName, String lastName, String email, Boolean memberSearch){
            // Get the list of field name for the object.
            String objectName = 'Account';
            List<Account> accountList = new List<Account>();
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            // Perform the actual query and put the results in the Map that is returned.
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ', withBanyanMembership__pr.Id';
            query += ' FROM ' + objectName;
            query += ' WHERE FirstName =: firstName AND LastName =: lastName AND PersonEmail =: email';
            if(memberSearch){
                query += ' AND withBanyanMembership__pc != null';
            }
            query += ' ORDER BY LastModifiedDate DESC';
            accountList = Database.query(query);
            return accountList;
        }

        public List<Account> selectNonMemberAccount(Set<Id> accountIds){
            // Get the list of field name for the object.
            String objectName = 'Account';
            List<Account> accountList = new List<Account>();
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            // Perform the actual query and put the results in the Map that is returned.
            // Tie-break on multiple matches: most recently created account wins (Weber 2026-07-15).
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ' FROM ' + objectName;
            query += ' WHERE Id IN :accountIds';
            query += ' AND withBanyanMembership__pc = null';
            query += ' ORDER BY CreatedDate DESC';
            accountList = Database.query(query);
            return accountList;
        }

        // Returns member accounts (withBanyanMembership__pc != null) from the given Id set; newest-created first.
        public List<Account> selectMemberAccount(Set<Id> accountIds){
            String objectName = 'Account';
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ', withBanyanMembership__pr.Id';
            query += ' FROM ' + objectName;
            query += ' WHERE Id IN :accountIds';
            query += ' AND withBanyanMembership__pc != null';
            query += ' ORDER BY CreatedDate DESC';
            return Database.query(query);
        }

        // Matches member accounts by exact PersonMobilePhone + FirstName + LastName —
        // supports the Phone + FN + LN member match for reservation and profile-sync guest resolution.
        public List<Account> selectMemberByFullNameAndPhone(String firstName, String lastName, Set<String> phones){
            String objectName = 'Account';
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);

            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ', withBanyanMembership__pr.Id';
            query += ' FROM ' + objectName;
            query += ' WHERE FirstName =: firstName AND LastName =: lastName AND PersonMobilePhone IN: phones';
            query += ' AND withBanyanMembership__pc != null';
            query += ' ORDER BY CreatedDate DESC';
            return Database.query(query);
        }

        public List<Contact> selectMemberByName(String firstName, String lastName){
            String fuzzyFirstName = '%'+firstName?.trim()+'%';
            String fuzzyLastName = '%'+lastName?.trim()+'%';
            if(fuzzyFirstName == null){
                return [SELECT  Id,
                            AccountId, 
                            Account.Id,
                            Account.Name, 
                            Account.PersonTitle,
                            Account.FirstName, 
                            Account.LastName,
                            Account.PersonEmail,
                            Account.PersonMobilePhone,
                            Account.BillingCountry,
                            Account.Guest_Id_PMS__pc,
                            (SELECT Id,MembershipNumber  FROM LoyaltyProgramMemberContact)
                    FROM Contact 
                    WHERE Account.LastName LIKE:fuzzyLastName
                ];
            }else if(fuzzyLastName == null){
                return [SELECT  Id,
                            AccountId, 
                            Account.Id,
                            Account.Name, 
                            Account.PersonTitle,
                            Account.FirstName, 
                            Account.LastName,
                            Account.PersonEmail,
                            Account.PersonMobilePhone,
                            Account.BillingCountry,
                            Account.Guest_Id_PMS__pc,
                            (SELECT Id,MembershipNumber  FROM LoyaltyProgramMemberContact)
                    FROM Contact 
                    WHERE Account.FirstName LIKE:fuzzyFirstName
                ];
            }
            return [SELECT  Id,
                            AccountId, 
                            Account.Id,
                            Account.Name, 
                            Account.PersonTitle,
                            Account.FirstName, 
                            Account.LastName,
                            Account.PersonEmail,
                            Account.PersonMobilePhone,
                            Account.BillingCountry,
                            Account.Guest_Id_PMS__pc,
                            (SELECT Id,MembershipNumber FROM LoyaltyProgramMemberContact)
                    FROM Contact 
                    WHERE Account.FirstName LIKE:fuzzyFirstName AND Account.LastName LIKE:fuzzyLastName
            ];
        }
        public List<Contact> selectMemberByEmail(String email){
            return [SELECT Id,
                            AccountId, 
                            Account.Id,
                            Account.Name, 
                            Account.PersonTitle,
                            Account.FirstName, 
                            Account.LastName,
                            Account.PersonEmail,
                            Account.PersonMobilePhone,
                            Account.BillingCountry,
                            Account.Guest_Id_PMS__pc,
                            (SELECT Id,MembershipNumber  FROM LoyaltyProgramMemberContact)
                    FROM Contact 
                    WHERE Account.PersonEmail =: email

            ];
        }
        public List<Contact>  selectMemberByPhone(String phone){
            return [SELECT Id,
                            AccountId, 
                            Account.Id,
                            Account.Name,
                            Account.PersonTitle, 
                            Account.FirstName, 
                            Account.LastName,
                            Account.PersonEmail,
                            Account.PersonMobilePhone,
                            Account.BillingCountry,
                            Account.Guest_Id_PMS__pc,
                            (SELECT Id,MembershipNumber FROM LoyaltyProgramMemberContact)
                    FROM Contact 
                    WHERE Account.PersonMobilePhone =: phone

            ];
        }
        public List<GuestPMSId__c> selectGuestPMSIds(Id accountId){
            return [SELECT Id, Account__c, ChildId__c, ParentId__c, CombineId__c, UnifyId__c, isPrimary__c,Account__r.PersonContactId,Account__r.WithBanyanMembershipNumber__c,Account__r.withBanyanMembership__pc ,Account__r.LastName
                    FROM GuestPMSId__c
                    WHERE Account__c =:accountId
                    ];
        }

        public List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds){
            return [SELECT Id, Account__c, ChildId__c, ParentId__c, CombineId__c, UnifyId__c, isPrimary__c,Account__r.PersonContactId,Account__r.PersonEmail, Account__r.PersonMobilePhone,Account__r.WithBanyanMembershipNumber__c,Account__r.withBanyanMembership__pc,Account__r.LastName
                    FROM GuestPMSId__c
                    WHERE ((ChildId__c IN: pmsIds AND ChildId__c != null) or (ParentId__c IN: pmsIds AND ParentId__c!=null))
                    ];
        }

        public List<GuestPMSId__c> selectNonMemberGuestPMSIds(Set<String> pmsIds){
            // Tie-break on multiple matches: most recently created ACCOUNT wins (Weber 2026-07-15) —
            // ordered by Account__r.CreatedDate, not the GuestPMSId record's own CreatedDate.
            return [SELECT Id, Account__c, ChildId__c, ParentId__c, CombineId__c, UnifyId__c, isPrimary__c,Account__r.PersonContactId,Account__r.PersonEmail, Account__r.PersonMobilePhone,Account__r.WithBanyanMembershipNumber__c,Account__r.withBanyanMembership__pc,Account__r.LastName
                    FROM GuestPMSId__c
                    WHERE ((ChildId__c IN: pmsIds AND ChildId__c != null) or (ParentId__c IN: pmsIds AND ParentId__c!=null))
                    AND Account__r.withBanyanMembership__pc = null ORDER BY Account__r.CreatedDate DESC
                    ];
        }

        public List<GuestPMSId__c> selectGuestPMSIds(Set<String> pmsIds, String email, String firstName, String lastName){
            return [SELECT Id, Account__c, ChildId__c, ParentId__c, CombineId__c, UnifyId__c, isPrimary__c,Account__r.PersonContactId,Account__r.PersonEmail, Account__r.PersonMobilePhone,Account__r.WithBanyanMembershipNumber__c,Account__r.withBanyanMembership__pc,Account__r.LastName
                    FROM GuestPMSId__c
                    WHERE ((ChildId__c IN: pmsIds AND ChildId__c != null) or (ParentId__c IN: pmsIds AND ParentId__c!=null))
                    AND Account__r.PersonEmail =: email AND Account__r.FirstName =: firstName AND Account__r.LastName =: lastName ORDER BY LastModifiedDate DESC
                    ];
        }

        // Mirrors selectGuestPMSIds(pmsIds, email, ...) but filters by PersonMobilePhone for mobile enrolments.
        public List<GuestPMSId__c> selectGuestPMSIdsByPhone(Set<String> pmsIds, String phone, String firstName, String lastName){
            return [SELECT Id, Account__c, ChildId__c, ParentId__c, CombineId__c, UnifyId__c, isPrimary__c,Account__r.PersonContactId,Account__r.PersonEmail, Account__r.PersonMobilePhone,Account__r.WithBanyanMembershipNumber__c,Account__r.withBanyanMembership__pc,Account__r.LastName
                    FROM GuestPMSId__c
                    WHERE ((ChildId__c IN: pmsIds AND ChildId__c != null) or (ParentId__c IN: pmsIds AND ParentId__c!=null))
                    AND Account__r.PersonMobilePhone =: phone AND Account__r.FirstName =: firstName AND Account__r.LastName =: lastName ORDER BY LastModifiedDate DESC
                    ];
        }

        public List<ContactPointEmail> selectContactPointEmailWithFirstName(Set<String> emails, String firstName){
            return [SELECT Id, EmailAddress,IsPrimary,ParentId
                    FROM ContactPointEmail 
                    WHERE EmailAddress IN: emails AND Parent.FirstName =: firstName
                    AND Parent.Type = 'Account' AND EmailFormattedResult__c != 'Invalid' AND Is_Blacklisted__c = false
            ];
        }

        public List<ContactPointPhone> selectContactPointPhoneWithLastName(Set<String> phones, String lastName){
            return [SELECT Id, TelephoneNumber ,IsPrimary,ParentId
                    FROM ContactPointPhone
                    WHERE TelephoneNumber IN: phones AND Parent.LastName =: lastName
                    AND Parent.Type = 'Account' AND PhoneNumberFormattedResult__c != 'Invalid' AND Is_Blacklisted__c = false
            ];
        }

        // Same as selectContactPointPhoneWithLastName but also requires an exact FirstName match —
        // used by the Phone + FN + LN member match where a stricter identity check is required.
        public List<ContactPointPhone> selectContactPointPhoneWithFullName(Set<String> phones, String firstName, String lastName){
            return [SELECT Id, TelephoneNumber ,IsPrimary,ParentId
                    FROM ContactPointPhone
                    WHERE TelephoneNumber IN: phones AND Parent.FirstName =: firstName AND Parent.LastName =: lastName
                    AND Parent.Type = 'Account' AND PhoneNumberFormattedResult__c != 'Invalid' AND Is_Blacklisted__c = false
            ];
        }

        public List<ContactPointEmail> selectContactPointEmail(Set<String> emails){
            return [SELECT Id, EmailAddress,IsPrimary,ParentId
                    FROM ContactPointEmail 
                    WHERE EmailAddress IN: emails AND Parent.Type = 'Account' AND EmailFormattedResult__c != 'Invalid' AND Is_Blacklisted__c = false

            ];
        }
        
        public List<ContactPointPhone> selectContactPointPhone(Set<String> phones){
            return [SELECT Id, TelephoneNumber ,IsPrimary,ParentId
                    FROM ContactPointPhone
                    WHERE TelephoneNumber IN: phones AND Parent.Type = 'Account' AND PhoneNumberFormattedResult__c != 'Invalid' AND Is_Blacklisted__c = false

            ];
        }

        public List<Account> selectMemberByMembershipNumber(String memberNumber){
            String objectName = 'Account';
            List<String> fieldNames = SObjectUtil.getFieldNamesForObject(objectName);
            String query = 'SELECT ' + String.join(fieldNames, ', ');
            query += ' FROM ' + objectName;
            query += ' WHERE WithBanyanMembershipNumber__c = :memberNumber';
            query += ' AND withBanyanMembership__pc != null';
            query += ' ORDER BY LastModifiedDate DESC';
            return Database.query(query);
        }

        // Groups ALL matching Accounts per email (not just one) — an unordered SOQL query
        // combined with a single-value map previously let one Account silently overwrite
        // another sharing the same email, discarding whichever the DB happened to return
        // last. Guests with multiple Person Accounts (one plain guest, one member) would
        // then have their membership silently dropped from the result. ORDER BY CreatedDate
        // DESC keeps candidate order deterministic (newest first), matching the tie-break
        // convention already used by selectNonMemberAccount/selectMemberAccount.
        // See docs/rca/visa-batch-duplicate-member-multi-account-rca.md.
        public Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails) {
            return selectPersonAccountsByEmails(emails, false);
        }

        // useFullFieldSet=false (default): the narrow, hand-written field list VisaCardholderBatch
        // has always used for its bulk by-email lookup — this can return multiple candidate
        // Accounts per email that get immediately discarded, so it stays cheap for that caller.
        // useFullFieldSet=true: builds the SELECT list dynamically via SObjectUtil.getFieldNamesForObject,
        // same pattern as selectPersonAccountByFullNameAndEmail/selectAccountByIds — for callers
        // (e.g. RegistrationAccountService, single-lookup) whose downstream code clones the
        // returned Account (EnrollmentUtils.createNewAccountRecord) and needs every field
        // present, not just the ones this method's original caller happened to need.
        public Map<String, List<Account>> selectPersonAccountsByEmails(Set<String> emails, Boolean useFullFieldSet) {
            Map<String, List<Account>> result = new Map<String, List<Account>>();
            if (emails == null || emails.isEmpty()) return result;

            String query;
            if (useFullFieldSet == true) {
                // withBanyanMembership__pc is a real Account field, already present in this
                // dynamic field list — appending it again below would be a duplicate-field error.
                List<String> fieldNames = SObjectUtil.getFieldNamesForObject('Account');
                query = 'SELECT ' + String.join(fieldNames, ', ');
            } else {
                query = 'SELECT Id, PersonContactId, PersonEmail, FirstName, LastName, Description, withBanyanMembership__pc';
            }
            query += ', withBanyanMembership__pr.Id';
            query += ', withBanyanMembership__pr.MembershipNumber';
            query += ', withBanyanMembership__pr.MemberStatus';
            query += ', withBanyanMembership__pr.Tag__c';
            query += ', withBanyanMembership__pr.TagExpiryDate__c';
            query += ', withBanyanMembership__pr.CompStayEligible__c';
            query += ' FROM Account';
            query += ' WHERE PersonEmail IN :emails';
            query += ' AND IsPersonAccount = true';
            query += ' ORDER BY CreatedDate DESC';

            for (Account acc : Database.query(query)) {
                if (String.isNotBlank(acc.PersonEmail)) {
                    String key = acc.PersonEmail.toLowerCase();
                    if (!result.containsKey(key)) {
                        result.put(key, new List<Account>());
                    }
                    result.get(key).add(acc);
                }
            }
            return result;
        }

        // Acquires an exclusive row lock on the given Account to serialize concurrent
        // DML transactions — used by EnrollmentUtils to prevent duplicate enrollment.
        public void lockAccountForUpdate(Id accountId) {
            List<Account> rowLock = [SELECT Id FROM Account WHERE Id = :accountId FOR UPDATE];
        }
    }
}
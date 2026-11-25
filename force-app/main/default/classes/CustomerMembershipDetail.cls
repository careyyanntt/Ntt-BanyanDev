/**
 * Descpription:
 * Apex class for handling customer membership details and enrollment in the Employee Portal.
 * This class provides methods to retrieve guest/member details, member vouchers, and to enroll a membership based on the provided enrollment request data.
 *
 * Functionalities:
 * - getGuestMemberDetail(Id accountId): Retrieves guest and membership details for a given Account ID, including the guest record, loyalty program member record, member tier, master tier list, and member benefits.
 * - getMemberVoucher(Id accountId): Retrieves a list of vouchers associated with the given Account ID.
 * - getInitFormData(): Provides initial data for the enrollment form, including user session information and picklist values for titles and countries.
 * - enrollmembership(EnrollmentRequest enrollRequest): Enrolls a membership based on the provided enrollment request data, which includes guest personal information and loyalty program details. This method also performs email validations before processing the enrollment.
 * 
 * Email Preconditions in enrollmembership:
 *  1) Null/blank email -> throws NoContactInformationException('Missing key details in member\'s profile.')
 *  2) Blacklisted email domain -> throws NoContactInformationException('Please verify email address')
 *  3) Duplicate email -> throws FoundExistMemberException('Email already exist')
 *
 * Notes:
 * - Uses AccountUtils for email validations.
 * - EnrollmentRequest.Email is required to pass preconditions.
 * 
 * Author: DigitalAlchemy
 * History:
 * - 2026-03-31: DigitalAlchemy
 *   Updated to add Email validations.
 * - 2026-06-30: DigitalAlchemy
 *   Applied compound withBanyanMembership__pc + __pr null check to prevent stale-Id false positives.
 * - 2026-07-16: DigitalAlchemy
 *   Aligned SaveResult fields to match the LWC contract deployed via HyperCare_AdHoc_v2.0
 *   (success/errors/id/loyaltyMemberId/email instead of isSuccess/message/recordId).
 */
public without sharing class CustomerMembershipDetail {
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getGuestMemberDetail(Id accountId) {
        Account guestRecord = AccountSelector.selectAccountById(accountId);
        LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMember(guestRecord.PersonContactId);
        LoyaltyMemberTier tier = LoyaltyMembershipSelector.selectLoyaltyMemberTier(member.Id);
        List<LoyaltyTier> masterTier = LoyaltyMembershipSelector.selectLoyaltyTierWithBANYAN();
        List<MemberBenefit> benefits = LoyaltyMembershipSelector.selectMemberBenefit(accountId);

        return new Map<String, Object>{
            'guest' => guestRecord,
            'member' => member, 
            'tier' => tier,
            'masterTier' => masterTier, 
            'benefits' => benefits 
        };
    }
    @AuraEnabled(cacheable=true)
    public static List<Voucher> getMemberVoucher(Id accountId) {
        return LoyaltyMembershipSelector.selectVoucherByAccountId(accountId);
    }

    @AuraEnabled
    public static Map<String, Object> getInitFormData(){
        EnrollmentRequest request = new EnrollmentRequest();
        request.ProgramId = LoyaltyMembershipSelector.WITH_BANYAN;
        UserSessionController.UserSession session = UserSessionController.getUserLoginSession();

        return new Map<String, Object>{
            'loginUserHotel' => 'BTTHPK',
            'formRequest' => request,
            'session' => session,
            'options' => new Map<String, Object>{
                'title'     => SObjectUtil.picklistValues('Contact', 'Salutation'),
                'country'   => SObjectUtil.picklistValues('Account', 'Country__c')
            }
        };
    }
    @AuraEnabled
    public static SaveResult enrollmembership(EnrollmentRequest enrollRequest){
        System.debug('enrollment request :'+enrollRequest);
        SaveResult result;
        try{
            Account accountRequest = enrollRequest.toAccount();
            
            // Email precondition checks (mirror EnrollmentListener behavior) using enrollRequest.Email
            // 1) Null/blank email -> NoContactInformationException
            if (AccountUtils.customerEmailNullCheck(accountRequest.PersonEmail, accountRequest.FirstName, accountRequest.LastName)) {
                // throw new AccountUtils.MissingKeyDetailsException('Missing key details in member\'s profile.');
                throw new AccountUtils.NoContactInformationException('Please update email address/contact number before enrolling guest again.');
            }
            
            // 2) Blacklisted email domain -> EmailVerificationException
            if (AccountUtils.proxyAgencyEmailDomainCheck(accountRequest.PersonEmail)) {
                throw new AccountUtils.EmailVerificationException('Please verify email address');
            }

            // 3) Duplicate email -> DuplicateEmailException
            RegistrationAccountService accountService = new RegistrationAccountService();
            LoyaltyProgramMember existMember = accountService.getExistingMemberByMemberEmail(accountRequest.PersonEmail);
            if(existMember != null){
                throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
            }else{
                List<User> duplicateUsers = UserUtils.memberEmailDupeCheck(accountRequest.PersonEmail);
                if (!duplicateUsers.isEmpty()) {
                    // throw new AccountUtils.DuplicateEmailException('Email already exist');
                    existMember = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(duplicateUsers.get(0).AccountId);
                    throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
                }
            }
            
            // Added exact match to find existing PersonAccount using FirstName, LastName, and Email to prevent creating duplicate accounts for the same guest.
            List<Account> personAccountList = AccountSelector.selectPersonAccountByFullNameAndEmail(accountRequest.FirstName, accountRequest.LastName, accountRequest.PersonEmail, false);
            Account accountToProcess = new Account();
            if(!personAccountList.isEmpty()){
                for(Account a : personAccountList){
                    if(a.withBanyanMembership__pc != null && a.withBanyanMembership__pr != null){
                        // If there is already a withBanyan Membership linked to the existing PersonAccount,
                        // throw FoundExistMemberException to prevent duplicate enrollment.
                        throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+personAccountList.get(0).WithBanyanMembershipNumber__c);
                    }
                }
                // If there is no withBanyan Membership linked, use the existing PersonAccount for enrollment to link the new membership instead of creating a new account.
                accountToProcess = personAccountList.get(0);
            }else{
                accountToProcess = accountRequest;
            }

            LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(accountToProcess, 'Employee Portal', EnrollRequest.HotelId, null);

            member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(member.Id);
            System.debug('dbMember :'+member);

            result = new SaveResult(true, new List<String>(), member.Contact.AccountId);
            result.statusCode      = 200;
            result.loyaltyMemberId = member.MembershipNumber;
            result.email           = member.Contact.Email;
        }catch(AccountUtils.NoContactInformationException ex){
            System.debug('ERROR  :'+ex.getStackTraceString());
            result = new SaveResult(false, new List<String>{ex.getMessage()}, null);
            createLog(JSON.serialize(enrollRequest), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        }catch(AccountUtils.EmailVerificationException ex){
            System.debug('ERROR  :'+ex.getStackTraceString());
            result = new SaveResult(false, new List<String>{ex.getMessage()}, null);
            createLog(JSON.serialize(enrollRequest), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        }catch(AccountUtils.FoundExistMemberException ex){
            System.debug('ERROR  :'+ex.getStackTraceString());
            result = new SaveResult(false, new List<String>{ex.getMessage()}, null);
            createLog(JSON.serialize(enrollRequest), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        }catch(Exception ex){
            System.debug('ERROR  :'+ex.getStackTraceString());
            result = new SaveResult(false, new List<String>{ex.getMessage()}, null);
            createLog(JSON.serialize(enrollRequest), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        }
        return result;
    }

    private static void createLog(String data, List<String> errors, String stackTrace){
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('POST-Enrollment-EmployeePortal')
                                                                                .direction('Inbound')
                                                                                .statusCode('None')
                                                                                .requestBody(data)
                                                                                .responseBody('')
                                                                                .errorMessage(String.join(errors, ',\n'))
                                                                                .errorStackTrace(stackTrace)
                                                                                .build();
            insert log;
    }

    public class EnrollmentRequest{
        @AuraEnabled public String PersonTitle {get;set;}
        @AuraEnabled public String FirstName {get;set;}
        @AuraEnabled public String LastName {get;set;}
        @AuraEnabled public String Phone {get;set;}
        @AuraEnabled public String Email {get;set;}
        @AuraEnabled public Date BirthDate {get;set;}
        @AuraEnabled public String WrittenLanguage {get;set;}
        @AuraEnabled public String NativeLanguage {get;set;}
        @AuraEnabled public String Address {get;set;}
        @AuraEnabled public String City {get;set;}
        @AuraEnabled public String Country {get;set;}
        @AuraEnabled public String PostalCode {get;set;}
        // Loyalty Member Part
        @AuraEnabled public String HotelId {get;set;}
        @AuraEnabled public String EmployeeId {get;set;}
        @AuraEnabled public String ProgramId {get;set;}

        public Account toAccount(){
            return new Account(
                RecordTypeId        = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
                PersonTitle         = this.PersonTitle,
                FirstName           = this.FirstName, 
                LastName            = this.lastName, 
                PersonEmail         = this.Email, 
                PersonMobilePhone   = this.Phone,
                PersonBirthdate     = this.BirthDate,
                Birthdate__pc       = this.BirthDate,
                Address_1__c        = this.Address, 
                City__c             = this.City, 
                Country_Code__c     = this.Country,
                Description         = ''
            );
        }
    }

    public class SaveResult{
        @AuraEnabled public Boolean         success         {get;set;}
        @AuraEnabled public Integer         statusCode      {get;set;}
        @AuraEnabled public String          loyaltyMemberId {get;set;}
        @AuraEnabled public Id              id              {get;set;}
        @AuraEnabled public List<String>    errors          {get;set;}
        @AuraEnabled public String          email           {get;set;}
        public SaveResult(Boolean success, List<String> errors, Id id){
            this.success = success;
            this.errors  = errors;
            this.id      = id;
        }
    }
}
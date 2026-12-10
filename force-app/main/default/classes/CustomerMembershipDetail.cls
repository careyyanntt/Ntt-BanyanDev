/**
 * Description:
 * Apex class for handling customer membership details and enrollment in the Employee Portal.
 * This class provides methods to retrieve guest/member details, member vouchers, and to enroll
 * a membership based on the provided enrollment request data.
 *
 * Functionalities:
 * - getGuestMemberDetail(Id accountId): Retrieves guest and membership details for a given Account ID.
 * - getMemberVoucher(Id accountId): Retrieves a list of vouchers associated with the given Account ID.
 * - getInitFormData(): Provides initial data for the enrollment form, including user session info and picklist values.
 * - enrollmembership(EnrollmentRequest enrollRequest): Enrolls a membership based on the provided enrollment request data.
 *
 * Validations in enrollmembership:
 *  Email:
 *   1) Null/blank email   -> NoContactInformationException
 *   2) Blacklisted domain -> EmailVerificationException
 *   3) Duplicate email    -> FoundExistMemberException
 *  Phone:
 *   When provided, Phone must be in the international format with a leading '+'
 *   followed by the country dialling code and a national number of an expected length.
 *   Spaces, dashes and parentheses are ignored during validation.
 *   Valid examples (China / +86): +86 138 1234 5678, +86-138-1234-5678, +8613812345678
 *   A Country without a configured rule is rejected (strict mode).
 *   Invalid -> InvalidPhoneNumberException('Phone number is invalid').
 *  Phone duplicate:
 *   When the phone already belongs to an Active LoyaltyProgramMember,
 *   the enrollment is rejected with FoundExistMemberException.
 *
 *   Storage: PersonMobilePhone is stored with the leading '+' kept, e.g. '+8613812345678'.
 *
 * Enrollment audit fields (written on LoyaltyProgramMember by EnrollmentUtils.createLoyaltyProgramMember):
 *  - Enrollment_Source_Hotel__c = enrollRequest.HotelId
 *  - Enrollment_By__c           = UserLoginSession__c.Username__c resolved from EmployeeId
 *  - Enrollment_Timestamp__c    = System.now()
 *
 * Author: DigitalAlchemy
 * History:
 * - 2026-03-31: DigitalAlchemy  Added Email validations.
 * - 2026-06-30: DigitalAlchemy  Applied compound withBanyanMembership__pc + __pr null check.
 * - 2026-07-16: DigitalAlchemy  Aligned SaveResult fields to match the LWC contract.
 * - 2026-12-07: Nttdata         Added Phone format validation by Country / Area (server-side guard).
 *                               Routed Employee Portal enrollment through the 8-arg
 *                               processMemberEnrollment overload so enrollment audit fields
 *                               (source hotel / enrolled by / timestamp) are stamped.
 * - 2026-12-09: Nttdata         Phone validation now requires the leading '+' international
 *                               format. Spaces / dashes / parentheses are stripped before
 *                               validation; PersonMobilePhone is stored WITH the leading '+'.
 *                               Strict mode: a Country with no configured rule is rejected
 *                               (matches LWC behaviour). Phone already on an Active member
 *                               is rejected with FoundExistMemberException.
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

            // Phone format check against Country / Area (server-side guard)
            validatePhoneByCountry(enrollRequest.Phone, enrollRequest.Country);

            // Email precondition checks (mirror EnrollmentListener behavior) using enrollRequest.Email
            // 1) Null/blank email -> NoContactInformationException
            if (AccountUtils.customerEmailNullCheck(accountRequest.PersonEmail, accountRequest.FirstName, accountRequest.LastName)) {
                throw new AccountUtils.NoContactInformationException('Please update email address/contact number before enrolling guest again.');
            }
            
            // 2) Blacklisted email domain -> EmailVerificationException
            if (AccountUtils.proxyAgencyEmailDomainCheck(accountRequest.PersonEmail)) {
                throw new AccountUtils.EmailVerificationException('Please verify email address');
            }

            // 3) Duplicate email -> FoundExistMemberException
            RegistrationAccountService accountService = new RegistrationAccountService();
            LoyaltyProgramMember existMember = accountService.getExistingMemberByMemberEmail(accountRequest.PersonEmail);
            if(existMember != null){
                throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
            }else{
                List<User> duplicateUsers = UserUtils.memberEmailDupeCheck(accountRequest.PersonEmail);
                if (!duplicateUsers.isEmpty()) {
                    existMember = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(duplicateUsers.get(0).AccountId);
                    throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
                }
            }

            // 4) Duplicate Phone-> FoundExistMemberException
            LoyaltyProgramMember existMemberPhone = accountService.getExistingMemberByMemberPhone(enrollRequest.Phone);
            if(existMemberPhone != null){
                throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMemberPhone.MembershipNumber);
            }else{
                List<User> duplicateUsersPhone = UserUtils.memberEmailDupeCheck(enrollRequest.Phone);
                if (!duplicateUsersPhone.isEmpty()) {
                    existMemberPhone = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(duplicateUsersPhone.get(0).AccountId);
                    throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMemberPhone.MembershipNumber);
                }
            }
            // validatePhoneNotActiveMember(enrollRequest.Phone);

            // Exact match to find existing PersonAccount using FirstName, LastName, and Email to prevent creating duplicate accounts.
            List<Account> personAccountList = AccountSelector.selectPersonAccountByFullNameAndEmail(accountRequest.FirstName, accountRequest.LastName, accountRequest.PersonEmail, false);
            Account accountToProcess = new Account();
            if(!personAccountList.isEmpty()){
                for(Account a : personAccountList){
                    if(a.withBanyanMembership__pc != null && a.withBanyanMembership__pr != null){
                        throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+personAccountList.get(0).WithBanyanMembershipNumber__c);
                    }
                }
                accountToProcess = personAccountList.get(0);
            }else{
                accountToProcess = accountRequest;
            }

            // Resolve the human-readable "Enrollment By" from UserLoginSession__c before
            // handing off to EnrollmentUtils, so the utility stays channel-agnostic.
            String enrollmentBy = resolveEnrollmentBy(enrollRequest.EmployeeId);

            // 8-arg overload: registeredHotelId -> Enrollment_Source_Hotel__c,
            // enrolledByPmsUser -> Enrollment_By__c; EnrollmentUtils stamps the timestamp.
            LoyaltyProgramMember member = EnrollmentUtils.processMemberEnrollment(
                accountToProcess,
                'Employee Portal',
                enrollRequest.HotelId,      // hotelId           -> RegisterProperty__c
                null,                       // guestPMSID        (not a PMS channel)
                null,                       // originalRequestBody
                enrollRequest.HotelId,      // registeredHotelId -> Enrollment_Source_Hotel__c
                enrollmentBy,               // enrolledByPmsUser -> Enrollment_By__c
                null                        // enrolMethod       -> 'Email' (default)
            );

            member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(member.Id);
            System.debug('dbMember :'+member);

            result = new SaveResult(true, new List<String>(), member.Contact.AccountId);
            result.statusCode      = 200;
            result.loyaltyMemberId = member.MembershipNumber;
            result.email           = member.Contact.Email;
        }catch(InvalidPhoneNumberException ex){
            System.debug('ERROR  :'+ex.getStackTraceString());
            result = new SaveResult(false, new List<String>{ex.getMessage()}, null);
            createLog(JSON.serialize(enrollRequest), new List<String>{ex.getMessage()}, ex.getStackTraceString());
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

    /**
     * Resolves the "Enrollment By" value from UserLoginSession__c.
     * The LWC sends EmployeeId = UserLoginSession__c.LoginName__c.
     * Prefers Username__c (email) as the human-readable identifier; falls back to LoginName__c,
     * then to the raw employeeId when no session record is found.
     */
    private static String resolveEnrollmentBy(String employeeId) {
        if (String.isBlank(employeeId)) {
            return null;
        }
        List<UserLoginSession__c> sessions = [
            SELECT Id, LoginName__c, Username__c, CreatedDate
            FROM UserLoginSession__c
            WHERE LoginName__c = :employeeId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (sessions.isEmpty()) {
            return employeeId;
        }
        UserLoginSession__c s = sessions[0];
        if (String.isNotBlank(s.Username__c)) {
            return s.Username__c;
        }
        if (String.isNotBlank(s.LoginName__c)) {
            return s.LoginName__c;
        }
        return employeeId;
    }

    // ===== Phone validation by Country / Area =====
    private static final String INVALID_PHONE_MESSAGE = 'Phone number is invalid';

    public class InvalidPhoneNumberException extends Exception {}

    public class PhoneRule {
        public String dialCode { get; private set; }
        public Set<Integer> nationalLengths { get; private set; }
        public PhoneRule(String dialCode, List<Integer> lengths) {
            this.dialCode = dialCode;
            this.nationalLengths = new Set<Integer>(lengths);
        }
    }

    // Keys are the *normalized* stored value of Account.Country__c (country full name, lower-cased).
    // Source: ActionValues export of Account.Country__c picklist.
    // dialCode carries the leading '+' so stored / compared values are in the
    // same "+<code><national>" shape the user types.
    private static final Map<String, PhoneRule> COUNTRY_PHONE_RULES = buildPhoneRules();

    private static Map<String, PhoneRule> buildPhoneRules() {
        Map<String, PhoneRule> rules = new Map<String, PhoneRule>();
        rules.put('australia',                                          new PhoneRule('+61',  new List<Integer>{9}));
        rules.put('brunei darussalam',                                  new PhoneRule('+673', new List<Integer>{7}));
        rules.put('cambodia',                                           new PhoneRule('+855', new List<Integer>{8, 9}));
        rules.put('china',                                              new PhoneRule('+86',  new List<Integer>{10, 11}));
        rules.put('hong kong',                                          new PhoneRule('+852', new List<Integer>{8}));
        rules.put('india',                                              new PhoneRule('+91',  new List<Integer>{10}));
        rules.put('indonesia',                                          new PhoneRule('+62',  new List<Integer>{9, 10, 11, 12}));
        rules.put('japan',                                              new PhoneRule('+81',  new List<Integer>{10}));
        rules.put('korea (the republic of)',                            new PhoneRule('+82',  new List<Integer>{9, 10}));
        rules.put('lao people\'s democratic republic (the)',            new PhoneRule('+856', new List<Integer>{8, 9}));
        rules.put('macao',                                              new PhoneRule('+853', new List<Integer>{8}));
        rules.put('malaysia',                                           new PhoneRule('+60',  new List<Integer>{9, 10}));
        rules.put('myanmar',                                            new PhoneRule('+95',  new List<Integer>{8, 9, 10}));
        rules.put('new zealand',                                        new PhoneRule('+64',  new List<Integer>{8, 9, 10}));
        rules.put('philippines (the)',                                  new PhoneRule('+63',  new List<Integer>{10}));
        rules.put('singapore',                                          new PhoneRule('+65',  new List<Integer>{8}));
        rules.put('taiwan (province of china)',                         new PhoneRule('+886', new List<Integer>{9}));
        rules.put('thailand',                                           new PhoneRule('+66',  new List<Integer>{9}));
        rules.put('united kingdom of great britain and northern ireland (the)', new PhoneRule('+44',  new List<Integer>{10}));
        rules.put('united states of america (the)',                     new PhoneRule('+1',   new List<Integer>{10}));
        rules.put('viet nam',                                           new PhoneRule('+84',  new List<Integer>{9, 10}));
        return rules;
    }

    // Tolerates legacy / hand-typed values.
    private static final Map<String, String> COUNTRY_ALIASES = new Map<String, String>{
        'brunei'         => 'brunei darussalam',
        'korea'          => 'korea (the republic of)',
        'south korea'    => 'korea (the republic of)',
        'laos'           => 'lao people\'s democratic republic (the)',
        'macau'          => 'macao',
        'philippines'    => 'philippines (the)',
        'taiwan'         => 'taiwan (province of china)',
        'uk'             => 'united kingdom of great britain and northern ireland (the)',
        'united kingdom' => 'united kingdom of great britain and northern ireland (the)',
        'usa'            => 'united states of america (the)',
        'united states'  => 'united states of america (the)',
        'vietnam'        => 'viet nam'
    };

    private static String normalizeCountry(String country) {
        if (String.isBlank(country)) {
            return '';
        }
        return country.trim().toLowerCase().replaceAll('\\s+', ' ');
    }

    /**
     * Normalises a user-typed phone number into "+<dialCode><nationalDigits>" form:
     *   - trims whitespace
     *   - removes spaces, dashes and parentheses
     *   - keeps the leading '+' untouched
     * Other characters (letters, extra '+' inside the number, etc.) are left alone
     * so the ^\+[0-9]+$ regex rejects them instead of the normaliser silently
     * repairing invalid input.
     */
    private static String normalizePhone(String phone) {
        if (String.isBlank(phone)) {
            return '';
        }
        return phone.trim().replaceAll('[\\s\\-()]', '');
    }

    private static PhoneRule resolvePhoneRule(String country) {
        String key = normalizeCountry(country);
        if (String.isBlank(key)) {
            return null;
        }
        String canonical = COUNTRY_ALIASES.containsKey(key) ? COUNTRY_ALIASES.get(key) : key;
        return COUNTRY_PHONE_RULES.get(canonical);
    }

    /**
     * Validates Phone against the selected Country / Area.
     * Accepts "+86 138 1234 5678", "+86-138-1234-5678", "+8613812345678" etc. by
     * normalising the raw input first (strip spaces / dashes / parentheses, keep '+'),
     * then requiring:
     *   1) a leading '+' followed by digits only
     *   2) starts with the country's dialling code (e.g. '+86')
     *   3) national (dialCode-stripped) length matches one of the allowed lengths
     * A Country without a configured rule is rejected (strict mode, mirrors LWC).
     * Blank is allowed (Phone is optional).
     */
    public static void validatePhoneByCountry(String phone, String country) {
        if (String.isBlank(phone)) {
            return;
        }
        String value = normalizePhone(phone);
        if (!Pattern.matches('^\\+[0-9]+$', value)) {
            throw new InvalidPhoneNumberException(INVALID_PHONE_MESSAGE);
        }

        PhoneRule rule = resolvePhoneRule(country);
        if (rule == null) {
            // Country has no rule configured -> reject (strict mode, mirrors LWC).
            // Add the country to COUNTRY_PHONE_RULES if it should be supported.
            throw new InvalidPhoneNumberException(INVALID_PHONE_MESSAGE);
        }

        if (!value.startsWith(rule.dialCode)) {
            throw new InvalidPhoneNumberException(INVALID_PHONE_MESSAGE);
        }
        Integer nationalLength = value.substring(rule.dialCode.length()).length();
        if (!rule.nationalLengths.contains(nationalLength)) {
            throw new InvalidPhoneNumberException(INVALID_PHONE_MESSAGE);
        }
    }

    /**
     * Rejects enrollment when the phone number already belongs to an Active member.
     * Phone is stored on Account.PersonMobilePhone in "+<dialCode><national>" form;
     * historical data may also exist without the leading '+', so both are checked.
     * A member is considered Active when the linked LoyaltyProgramMember.MemberStatus
     * is 'Active'.
     */
    // private static void validatePhoneNotActiveMember(String phone) {
    //     if (String.isBlank(phone)) {
    //         return;
    //     }
    //     String normalizedPhone = normalizePhone(phone);
    //     if (String.isBlank(normalizedPhone)) {
    //         return;
    //     }
    //     String phoneWithoutPlus = normalizedPhone.startsWith('+')
    //         ? normalizedPhone.substring(1)
    //         : normalizedPhone;

    //     List<Account> phoneMatches = [
    //         SELECT Id,
    //                PersonMobilePhone,
    //                withBanyanMembership__pc,
    //                withBanyanMembership__pr.MemberStatus,
    //                withBanyanMembership__pr.MembershipNumber
    //         FROM Account
    //         WHERE PersonMobilePhone IN (:normalizedPhone, :phoneWithoutPlus)
    //           AND withBanyanMembership__pc != null
    //         LIMIT 1
    //     ];
    //     if (phoneMatches.isEmpty()) {
    //         return;
    //     }
    //     Account match = phoneMatches[0];
    //     if (match.withBanyanMembership__pr != null
    //         && (match.withBanyanMembership__pr.MemberStatus == 'Active' || match.withBanyanMembership__pr.MemberStatus == 'Pending Activation')) {
    //         throw new AccountUtils.FoundExistMemberException(
    //             'Existing active member with this phone number: '
    //             + match.withBanyanMembership__pr.MembershipNumber
    //         );
    //     }
    // }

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
                // Store WITH the leading '+' kept, e.g. '+8613812345678'.
                // Only formatting characters (spaces / dashes / parentheses) are stripped.
                PersonMobilePhone   = normalizePhone(this.Phone),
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
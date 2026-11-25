/*
* Auto Generated Headless Registration Handler
*/
global class AutocreatedHeadlessSelfReg1753122749673 implements Auth.HeadlessSelfRegistrationHandler {

    private static final String CUSTOMER_ACCOUNT = 'My Account';

    private Account constructNewAccountRecord(Auth.UserData data) {
        String phoneNumber = (data.attributeMap.containsKey('phone') && data.attributeMap.get('phone') != null)?data.attributeMap.get('phone') :'';
        Account newAccount = new Account(      
                                                FirstName = data.firstName,
                                                LastName = data.lastName,
                                                PersonEmail = data.email,
                                                PersonMobilePhone = phoneNumber,
                                                RecordTypeId=Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
                                                Number_of_Stays__c = 0,
                                                Stay_Count__c = 0, 
                                                Spend_Amount__c = 0,
                                                Description = ''
                                            );

            return newAccount;
    }

    private void prepareUserData(Auth.UserData data, User u){
        
        String name, firstName, lastName, username, alias, email, phone,registerProperty,registerSource;

        firstName = 'change-me';
        lastName = 'change-me';
        email = 'change@me.com';
        name = '';
        if(data.email != null && data.email != '')
            email = data.email;
        if(data.firstName != null && data.firstName != '')
            firstName = data.firstName;
        if(data.LastName != null && data.lastName != '')
            lastName = data.lastName;
        if(data.attributeMap.containsKey('full_name'))
            name = data.attributeMap.get('full_name');
        if(data.attributeMap.containsKey('name'))
            name = data.attributeMap.get('name');
        if(firstName == 'change-me' && name != '')
            firstName = name.substringBefore(' ');
        if(lastName == 'change-me' && name.substringAfter(' ') != '')
            lastName = name.substringAfter(' ');
        if(data.attributeMap.containsKey('phone') && data.attributeMap.get('phone') != null && data.attributeMap.get('phone') != '')
            phone = data.attributeMap.get('phone');
        if(data.attributeMap.containsKey('RegisterProperty__c') &&data.attributeMap.get('RegisterProperty__c')!=null ){
            registerProperty = data.attributeMap.get('RegisterProperty__c');
        }
        if(data.attributeMap.containsKey('RegisterSource__c') &&data.attributeMap.get('RegisterSource__c')!=null ){
            registerSource = data.attributeMap.get('RegisterSource__c');
        }

        Integer rand = Math.round(Math.random()*100000000);
        if(data.attributeMap.containsKey('username')){
            username = data.attributeMap.get('username');
        }else{
            username = lastName + '.' + rand + '@social-sign-on.com';
        }
        alias = firstName;

        if(alias.length() > 8)
            alias = alias.substring(0, 8);
        u.Username = username;
        u.Email = email;
        u.LastName = lastName;
        u.FirstName = firstName;
        u.MobilePhone = phone;
        u.Alias = alias;
        u.LanguageLocaleKey = UserInfo.getLanguage();
        u.LocaleSidKey = UserInfo.getLocale();
        u.EmailEncodingKey = 'UTF-8';
        u.TimeZoneSidKey = UserInfo.getTimezone().getID();
        u.RegisterProperty__c = registerProperty;
        u.RegisterSource__c = registerSource;

        // List<User> users = [SELECT Id, Email, isActive FROM User WHERE Email =:u.Email and Profile.Name = 'MemberPortalGuest' and isActive = true ];
        // if(!users.isEmpty()) throw new MemberListener.MemberListenerException('duplicate email found.');

    }


    global User createUser(Id profileId, Auth.UserData data, String customUserDataMap, String experienceId, String password){
        createLog(JSON.serialize(data), new List<String>{}, '');
        
        // Email precondition validations (start ~line 112):
        // 1) Null/blank email -> throw NoContactInformationException
        // 2) Blacklisted email domain -> throw NoContactInformationException
        // 3) Duplicate email -> throw FoundExistMemberException
        try {
            User u = new User();
            // 1) Null/blank email -> NoContactInformationException
            if (AccountUtils.customerEmailNullCheck(data.email, data.firstName, data.lastName)) {
                // Replace from 'Missing key details in member\'s profile.' error to 'Please update email address/contact number before enrolling guest again.'
                throw new AccountUtils.NoContactInformationException('Please update email address/contact number before enrolling guest again.');
            }
            // 2) Blacklisted email domain -> EmailVerificationException
            if (AccountUtils.proxyAgencyEmailDomainCheck(data.email)) {
                throw new AccountUtils.EmailVerificationException('Please verify email address');
            }
            // 3) Duplicate email -> DuplicateEmailException
            List<User> duplicateUsers = UserUtils.memberEmailDupeCheck(data.email);
            if (!duplicateUsers.isEmpty()) {
                // Replaced from 'Email already exist' error to 'Existing withBanyan Member ID: '
                LoyaltyProgramMember existMember = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(duplicateUsers.get(0).AccountId);
                throw new AccountUtils.FoundExistMemberException('Existing withBanyan Member ID: '+existMember.MembershipNumber);
            }
            
            // Added exact match to find existing PersonAccount using FirstName, LastName, and Email to prevent creating duplicate accounts for the same guest.
            List<Account> personAccountList = AccountSelector.selectPersonAccountByFullNameAndEmail(data.firstName, data.lastName, data.email, false);
            Account accountToProcess = new Account();
            LoyaltyProgramMember memberRecord;
            if(!personAccountList.isEmpty()){
                // Check if there is already a withBanyan Member linked to the Account (via GuestPMSId__c), 
                // if yes, throw exception to prevent duplicate enrollment and prompt user to contact support with the existing member ID for resolution.
                Set<Id> accountIdSet = new Set<Id>();
                for(Account acc : personAccountList){
                    accountIdSet.add(acc.Id);
                }

                List<LoyaltyProgramMember> memberList = new List<LoyaltyProgramMember>();
                if(data.attributeMap.containsKey('loyaltyProgramMember')){
                    String loyaltyMember = data.attributeMap.get('loyaltyProgramMember');
                    memberList  = LoyaltyMembershipSelector.selectMemberByMemberId(loyaltyMember);
                }else if(data.email != null ){
                    memberList = LoyaltyMembershipSelector.selectMemberByEmail(data.email);
                }else {
                    memberList = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByAccountIds(accountIdSet);
                }

                for(Account a : personAccountList){
                    if(a.withBanyanMembership__pc != null && !memberList.isEmpty()){
                        // Proceed with creating User creds
                        memberRecord = memberList.get(0);
                        memberRecord.MemberStatus = 'Active';
                        update memberRecord;
                        break;
                    }
                }
                accountToProcess = personAccountList.get(0);
            }else{
                accountToProcess = constructNewAccountRecord(data);
            }
            
            prepareUserData(data, u);
            u.ProfileId = profileId;

            if(memberRecord == null && (personAccountList.isEmpty() || accountToProcess?.withBanyanMembership__pc == null)){
                memberRecord = EnrollmentUtils.processMemberEnrollment(accountToProcess, u.RegisterSource__c, u.RegisterProperty__c, null);
            }

            // Ensure memberRecord is present before accessing its fields.
            if (memberRecord != null) {
                memberRecord = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(memberRecord.Id);
                System.debug('data '+JSON.serialize(data));
                // Guard against null ContactId
                if (memberRecord != null && memberRecord.ContactId != null) {
                    u.ContactId = memberRecord.ContactId;
                } else {
                    // Log missing contact/member information
                    createLog(JSON.serialize(data), new List<String>{'Member record or ContactId is null after enrollment.'}, '');
                }

                List<LoyaltyMemberTier> memberTiers = [SELECT Id, TierExpirationDate From LoyaltyMemberTier WHERE LoyaltyMemberId =:memberRecord.Id ];
                if(!memberTiers.isEmpty()){
                    Date endOfThisYear = Date.newInstance(System.today().year()+1, 1,1).addDays(-1);
                    memberTiers.get(0).TierExpirationDate = endOfThisYear;
                    update memberTiers;
                }
            } else {
                // memberRecord is null — log and avoid dereferencing
                createLog(JSON.serialize(data), new List<String>{'Member record is null; skipping contact assignment and tier update.'}, '');
            }
            return u;
        } catch (AccountUtils.EmailVerificationException ex) {
            createLog(JSON.serialize(data), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        } catch (AccountUtils.FoundExistMemberException ex) {
            createLog(JSON.serialize(data), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        } catch (Exception ex) {
            createLog(JSON.serialize(data), new List<String>{ex.getMessage()}, ex.getStackTraceString());
        }
        return null;
    }
    
    public static void createLog(String data, List<String> errors, String stackTrace){
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('POST-Enrollment-MemberPortal')
                                                                                .direction('Inbound')
                                                                                .statusCode('None')
                                                                                .requestBody(data)
                                                                                .responseBody('')
                                                                                .errorMessage(String.join(errors, ',\n'))
                                                                                .errorStackTrace(stackTrace)
                                                                                .build();
        Database.insert(log, false);
    }
}
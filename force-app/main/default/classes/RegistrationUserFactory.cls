/**
 * @description Factory class for constructing User records from Auth.UserData
 * @author Refactored Architecture
 *
 * History:
 * 2026-08-14: DigitalAlchemy
 * extractRegisterSource now defaults to LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL
 * when the 'RegisterSource__c' attribute is absent OR blank. Confirmed live in PROD
 * (IntegrationLog__c a03RA00001jf7ZOYAY): the Member Portal login page sends the attribute
 * as an empty string rather than omitting it, so the prior null-only check let it through
 * and LoyaltyProgramMember.RegisterSource__c landed blank for every self-enrollment.
 *
 */
public without sharing class RegistrationUserFactory {
    
    private static final String DEFAULT_FIRSTNAME = 'change-me';
    private static final String DEFAULT_LASTNAME = 'change-me';
    private static final String DEFAULT_EMAIL = 'change@me.com';
    private static final String SOCIAL_USERNAME_DOMAIN = '@social-sign-on.com';
    
    /**
     * @description Builds a User record from Auth.UserData
     * @param profileId The profile Id to assign
     * @param userData Auth.UserData containing user information
     * @param contactId The Contact Id to link the user to
     * @return User The constructed user record (not yet inserted)
     */
    public User buildUser(Id profileId, Auth.UserData userData, Id contactId) {
        User newUser = new User();
        newUser.ProfileId = profileId;
        newUser.ContactId = contactId;
        
        // Parse and set name fields
        setNameFields(newUser, userData);
        
        // Set email
        newUser.Email = String.isNotBlank(userData.email) ? userData.email : DEFAULT_EMAIL;
        
        // Set phone
        newUser.MobilePhone = extractPhone(userData);
        
        // Set username
        newUser.Username = generateUsername(userData, newUser.LastName);
        
        // Set alias (max 8 characters)
        newUser.Alias = generateAlias(newUser.FirstName);
        
        // Set locale and timezone
        newUser.LanguageLocaleKey = UserInfo.getLanguage();
        newUser.LocaleSidKey = UserInfo.getLocale();
        newUser.EmailEncodingKey = 'UTF-8';
        newUser.TimeZoneSidKey = UserInfo.getTimezone().getID();
        
        // Set custom registration fields
        newUser.RegisterProperty__c = extractRegisterProperty(userData);
        newUser.RegisterSource__c = extractRegisterSource(userData);
        
        return newUser;
    }
    
    /**
     * @description Parses and sets FirstName and LastName from various sources
     * @param user The User record to populate
     * @param userData Auth.UserData containing user information
     */
    @TestVisible
    private void setNameFields(User user, Auth.UserData userData) {
        String firstName = DEFAULT_FIRSTNAME;
        String lastName = DEFAULT_LASTNAME;
        
        // Try to get from direct fields
        if (String.isNotBlank(userData.firstName)) {
            firstName = userData.firstName;
        }
        if (String.isNotBlank(userData.lastName)) {
            lastName = userData.lastName;
        }
        
        // Try to parse from full_name or name attribute
        String fullName = extractFullName(userData);
        if (String.isNotBlank(fullName)) {
            if (firstName == DEFAULT_FIRSTNAME && fullName.contains(' ')) {
                firstName = fullName.substringBefore(' ');
            }
            if (lastName == DEFAULT_LASTNAME) {
                String parsedLastName = fullName.substringAfter(' ');
                if (String.isNotBlank(parsedLastName)) {
                    lastName = parsedLastName;
                }
            }
        }
        
        user.FirstName = firstName;
        user.LastName = lastName;
    }
    
    /**
     * @description Extracts full name from attribute map
     * @param userData Auth.UserData containing user information
     * @return String The full name or empty string
     */
    @TestVisible
    private String extractFullName(Auth.UserData userData) {
        if (userData.attributeMap.containsKey('full_name')) {
            return userData.attributeMap.get('full_name');
        }
        if (userData.attributeMap.containsKey('name')) {
            return userData.attributeMap.get('name');
        }
        return '';
    }
    
    /**
     * @description Extracts phone from attribute map
     * @param userData Auth.UserData containing user information
     * @return String The phone number or null
     */
    @TestVisible
    private String extractPhone(Auth.UserData userData) {
        if (userData.attributeMap.containsKey('phone') && 
            String.isNotBlank(userData.attributeMap.get('phone'))) {
            return userData.attributeMap.get('phone');
        }
        return null;
    }
    
    /**
     * @description Generates username from userData or creates default
     * @param userData Auth.UserData containing user information
     * @param lastName The user's last name
     * @return String The generated username
     */
    @TestVisible
    private String generateUsername(Auth.UserData userData, String lastName) {
        if (userData.attributeMap.containsKey('username')) {
            return userData.attributeMap.get('username');
        }
        
        // Generate random username for social sign-on
        Integer randomNumber = Math.round(Math.random() * 100000000);
        return lastName + '.' + randomNumber + SOCIAL_USERNAME_DOMAIN;
    }
    
    /**
     * @description Generates alias from first name (max 8 characters)
     * @param firstName The user's first name
     * @return String The generated alias
     */
    @TestVisible
    private String generateAlias(String firstName) {
        if (firstName.length() > 8) {
            return firstName.substring(0, 8);
        }
        return firstName;
    }
    
    /**
     * @description Extracts RegisterProperty from attribute map
     * @param userData Auth.UserData containing user information
     * @return String The property Id or null
     */
    @TestVisible
    public String extractRegisterProperty(Auth.UserData userData) {
        if (userData.attributeMap.containsKey('RegisterProperty__c') &&
            userData.attributeMap.get('RegisterProperty__c') != null) {
            return userData.attributeMap.get('RegisterProperty__c');
        }
        return null;
    }
    
    /**
     * @description Extracts RegisterSource from attribute map, defaulting to 'Member Portal'
     * when the attribute is missing or blank (the login page sometimes sends it as an empty
     * string rather than omitting it, which the old null-only check let through as blank).
     * @param userData Auth.UserData containing user information
     * @return String The register source, defaulting to 'Member Portal'
     */
    @TestVisible
    public String extractRegisterSource(Auth.UserData userData) {
        if (userData.attributeMap.containsKey('RegisterSource__c') &&
            String.isNotBlank(userData.attributeMap.get('RegisterSource__c'))) {
            return userData.attributeMap.get('RegisterSource__c');
        }
        return LoyaltyProgramMemberConstants.ENROL_SOURCE_MEMBER_PORTAL;
    }
}
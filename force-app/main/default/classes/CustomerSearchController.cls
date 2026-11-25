public with sharing class CustomerSearchController {
    @AuraEnabled(cacheable=true)
    public static List<Account> searchCustomers(String searchTerm) {
        return AccountSelector.searchCustomer(searchTerm);
    }
    @AuraEnabled
    public static List<Member> searchCustomersBySearchTerm(SearchRequest searchRequest){
        System.debug('Search Request :: '+JSON.serialize(searchRequest));
        List<Member> accounts = new List<Member>();
        if(searchRequest.isMemberSearch){
            List<LoyaltyProgramMember> members = new List<LoyaltyProgramMember>();
            if(searchRequest.searchField == 'Name'){
                members = LoyaltyMembershipSelector.selectMemberByName(searchRequest.searchFirstName, searchRequest.searchLastName);
            }else if(searchRequest.searchField == 'Phone'){
                members = LoyaltyMembershipSelector.selectMemberByPhone(searchRequest.searchTerm);
            }else if(searchRequest.searchField == 'Email'){
                members = LoyaltyMembershipSelector.selectMemberByEmail(searchRequest.searchTerm);
            }else if(searchRequest.searchField == 'ID'){
                members = LoyaltyMembershipSelector.selectMemberByMemberId(searchRequest.searchTerm);
            }
            for(LoyaltyProgramMember member :members){
                Account thisAccount = member.Contact.Account;
                Member eachMember  = new Member();
                eachMember.recordID = thisAccount.Id;
                eachMember.membershipNumber = member.MembershipNumber;
                eachMember.title = thisAccount.PersonTitle;
                eachMember.firstName = thisAccount.FirstName;
                eachMember.lastName = thisAccount.LastName;
                eachMember.email = thisAccount.PersonEmail;
                eachMember.phone = thisAccount.PersonMobilePhone;
                eachMember.tier = (member.Loyalty_Member_Tier!=null && !member.Loyalty_Member_Tier.isEmpty()) ?member.Loyalty_Member_Tier.get(0).Name:'';
                eachMember.joinSince = member.EnrollmentDate;
                accounts.add(eachMember);
            }
        }else{
            List<Contact> contacts = new List<Contact>();
            if(searchRequest.searchField == 'Name'){
                contacts = AccountSelector.selectMemberByName(searchRequest.searchFirstName, searchRequest.searchLastName);
            }else if(searchRequest.searchField == 'Phone'){
                contacts = AccountSelector.selectMemberByPhone(searchRequest.searchTerm);
            }else if(searchRequest.searchField == 'Email'){
                contacts = AccountSelector.selectMemberByEmail(searchRequest.searchTerm);
            }else if(searchRequest.searchField == 'ID'){
                List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByMemberId(searchRequest.searchTerm);
                for(LoyaltyProgramMember member :members){
                    Account thisAccount = member.Contact.Account;
                    Member eachMember  = new Member();
                    eachMember.recordID = thisAccount.Id;
                    eachMember.membershipNumber = member.MembershipNumber;
                    eachMember.title = thisAccount.PersonTitle;
                    eachMember.firstName = thisAccount.FirstName;
                    eachMember.lastName = thisAccount.LastName;
                    eachMember.email = thisAccount.PersonEmail;
                    eachMember.phone = thisAccount.PersonMobilePhone;
                    eachMember.tier = member.Loyalty_Member_Tier!=null?member.Loyalty_Member_Tier.get(0).Name:'';
                    eachMember.joinSince = member.EnrollmentDate;
                    accounts.add(eachMember);
                }
            }
            Set<ID> contactIds = new Set<ID>();
            for(Contact cont :contacts){
                contactIds.add(cont.Id);                
            }
            Map<Id, LoyaltyProgramMember> memberByContactId = new Map<Id, LoyaltyProgramMember>();
            if(!contactIds.isEmpty()){
                List<LoyaltyProgramMember> thisMembers = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByContactIds(contactIds);
                for(LoyaltyProgrammember member :thisMembers){
                    memberByContactId.put(member.ContactId, member);
                }
            }
            for(Contact cont :contacts){
                Account thisAccount = cont.Account; 
                Member eachMember  = new Member();
                LoyaltyProgramMember contactMember = memberByContactId.get(cont.Id);
                if(contactMember != null ){
                    eachMember.membershipNumber = contactMember.MembershipNumber;
                    eachMember.tier = contactMember.Loyalty_Member_Tier.get(0).Name;
                    eachMember.joinSince = contactMember.EnrollmentDate;
                }
                
                // eachMember.membershipNumber = member.MembershipNumber;
                eachMember.recordID = thisAccount.Id;
                eachMember.title = thisAccount.PersonTitle;
                eachMember.firstName = thisAccount.FirstName;
                eachMember.lastName = thisAccount.LastName;
                eachMember.email = thisAccount.PersonEmail;
                eachMember.phone = thisAccount.PersonMobilePhone;
                accounts.add(eachMember);
            }
        }
        return accounts;
    }
     
    public class SearchRequest{
        @AuraEnabled public String searchField { get; set; }
        @AuraEnabled public String searchTerm { get; set; } 
        @AuraEnabled public String searchFirstName { get; set; } 
        @AuraEnabled public String searchLastName { get; set; }
        @AuraEnabled public Boolean isMemberSearch { get; set; }
    }
    public class Member{
        @AuraEnabled public Id      recordID {get;set;}
        @AuraEnabled public String  membershipNumber {get;set;}
        @AuraEnabled public String  title {get;set;}
        @AuraEnabled public String  firstName {get;set;}
        @AuraEnabled public String  lastName {get;set;}
        @AuraEnabled public String  email {get;set;}
        @AuraEnabled public String  phone {get;set;}
        @AuraEnabled public String  tier {get;set;}
        @AuraEnabled public Date    joinSince {get;set;}
    }
}
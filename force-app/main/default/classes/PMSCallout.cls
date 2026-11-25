public class PMSCallout {
    public static void updateGuestMembership(Account oldRecord,Account newRecord){
        UpdateGuestAPI handler = new UpdateGuestAPI(oldRecord, newRecord);
        handler.execute();
        handler.callout();
    }

    public class UpdateGuestAPI{
        // parameter receive
        private Account oldAccount; 
        private Account newAccount;
        // indicator
        private Boolean isChangePhone; 
        private Boolean isChangeEmail;  
        private Boolean isChangeTier;
        private Boolean isChangeMember;
        // query data
        private List<GuestPMSId__c> relatedPMSIds; 
        private LoyaltyProgramMember member;
        private APICredential__mdt apiConfig;

        // payload 
        private UpdateGuestRequest payload;

        private Map<String,String> headers; 
        private String body;

        public UpdateGuestAPI(Account oldRecord,Account newRecord){
            this.oldAccount = oldRecord; 
            this.newAccount = newRecord;
            this.headers = new Map<String,String>();
            this.payload = new UpdateGuestRequest();
            this.payload.requestPayload = new requestPayload();

        }
        public void execute(){
            this.calculateIndicator();
            this.queryRelatedData();
            this.constrctPayload();
        }

        private void calculateIndicator(){
            this.isChangeEmail = this.oldAccount.PersonEmail != this.newAccount.PersonEmail; 
            this.isChangePhone = this.oldAccount.PersonMobilePhone != this.newAccount.PersonMobilePhone;
            this.isChangeTier = this.oldAccount.withBanyanPMSTier__c != this.newAccount.withBanyanPMSTier__c;
            this.isChangeMember = this.oldAccount.WithBanyanMembershipNumber__c != this.newAccount.WithBanyanMembershipNumber__c;
        }
        private void queryRelatedData(){
            
            this.member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberFromAccountId(this.newAccount.Id);
            this.relatedPMSIds = AccountSelector.selectGuestPMSIds(this.newAccount.Id);
            this.apiConfig = CustomMetdataSelector.selectMapAPIcredentialByNames(new Set<String>{'MulesoftPMS'}).get('MulesoftPMS');
        }
        private void constrctPayload(){
            this.constructProfileMembership();
            this.constructHotelProfileMap();
            this.constructEmail();
            this.constructPhone();
            this.constructAPICallout();
        }
        private void constructProfileMembership(){
            if(this.member != null && this.member.Id != null && (this.isChangeTier || isChangeMember) ){
                PMSCallout.profileMembership memberProfile = new PMSCallout.profileMembership();
                memberProfile.nameOnCard = this.member.Contact.Account.Name;
                memberProfile.membershipId = this.member.MembershipNumber;
                memberProfile.membershipType = 'WBT';
                memberProfile.membershipType = (!this.member.Loyalty_Member_Tier.isEmpty())? this.member.Loyalty_Member_Tier.get(0).LoyaltyTier.PMSMemberType__c:memberProfile.membershipType;
                memberProfile.signupDate = this.member.EnrollmentDate;

                PMSCallout.profileIdList profileId = new PMSCallout.profileIdList();
                profileId.type = 'Profile';
                profileId.id = 'replace_profileid';

                this.payload.requestPayload.profileMemberships = new List<PMSCallout.profileMembership>{memberProfile};
                this.payload.requestPayload.profileIdList = new List<PMSCallout.profileIdList>{profileId};
            }else if(this.member != null && this.member.Id != null && !(this.isChangeTier || this.isChangeMember) ){
                this.payload.requestPayload = null;
            }
        }
        private void constructHotelProfileMap(){
            this.payload.hotelProfileMapList = new List<PMSCallout.hotelProfileMapList>();
            List<PMSIntegrationLog__c> hotelIdLogs = new List<PMSIntegrationLog__c>();
            String groupId = String.valueOf(System.currentTimeMillis());
            String lastName = '';
            for(GuestPMSId__c pmsId :this.relatedPMSIds){
                String hotelId = pmsId.ChildId__c.left(6);
                String guestId = pmsId.ChildId__c.substring(7);
                lastName = pmsId.Account__r.LastName;
                hotelIdLogs.add(new PMSIntegrationLog__c(
                    GroupId__c      = hotelId+'_'+guestId+'_'+groupId, 
                    PMSGuestId__c   = guestId, 
                    PMSHotelId__c   = hotelId
                )); 
            }

            upsert hotelIdLogs; 

            for(PMSIntegrationLog__c jobLog:hotelIdLogs){
                PMSCallout.hotelProfileMapList hotelProfile = new PMSCallout.hotelProfileMapList();
                hotelProfile.hotelid = jobLog.PMSHotelId__c;
                hotelProfile.profileid = jobLog.PMSGuestId__c;
                hotelProfile.lastName = lastName;
                hotelProfile.jobId = jobLog.Id;

                this.payload.hotelProfileMapList.add(hotelProfile);
            }
        }
        private void constructEmail(){
            if(isChangeEmail) this.payload.emailAddress = this.newAccount.PersonEmail;
        }
        private void constructPhone(){
            if(isChangePhone) this.payload.phoneNumber = this.newAccount.PersonMobilePhone;
        }


        private void constructAPICallout(){
            this.headers.put('Content-Type', 'application/json');
            this.headers.put('Accept', 'application/json');
            String requestBody = JSON.serialize(this.payload);

            String signingKey = this.apiConfig.SigningKey__c;
            Blob keyBlob = Blob.valueOf(signingKey);
            Blob dataBlob = Blob.valueOf(requestBody);
            Blob signatureBlob = Crypto.generateMac('HMACSHA256', dataBlob, keyBlob);
            String signature = EncodingUtil.base64Encode(signatureBlob);

            this.headers.put('x-signature', signature);
            this.body = requestBody;
        }

        public void callout(){
            System.enqueueJob(new CalloutQueueable(this.apiConfig.DomainURL__c,'POST',this.headers,this.body ));   
        }
    }


    public class UpdateGuestRequest{
        public requestPayload requestPayload;
        public List<hotelProfileMapList> hotelProfileMapList;
        public String phoneNumber; 
        public String emailAddress;
    }

    public class requestPayload{
        public List<profileMembership>  profileMemberships;
        public List<profileIdList>      profileIdList;
    }
    public class profileMembership{
        public String nameOnCard;
        public String membershipId; 
        public String membershipType; 
        public Date   signupDate; 
    }
    public class profileIdList{
        public String type; 
        public String id;
    }
    public class hotelProfileMapList{
        public String hotelid;
        public String profileid;
        public String lastName;
        public String jobId;
    }
    public class PMSCalloutException extends Exception{}
}
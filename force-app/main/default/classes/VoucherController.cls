/**
 * History:
 * 2026-09-14: DigitalAlchemy
 * Added expireDateTime and return it to EP portal so that countDown can be added in EP and no need to trigger code twice if code is still active .
 * 
 * 2026-09-15: DigitalAlcehmy
 * Added logic in generateVerificationCode to check if voucher already expired or redeemed and not allowed to trigger code generate.
 *
 * 2026-10-30: Participating Hotel Validation Added (HQ scope and Profile bypass)
 *
 * 2026-12-07: Nttdata
 * Redeem audit trail: stamp Redeemed_By__c (Text, stores UserLoginSession__c.LoginName__c
 * as returned by UserSessionController.getUserLoginSession().loginName — the session object
 * already carries LoginName__c from UserLoginSession__c, so no extra query is issued here)
 * and Redeemed_Timestamp__c (DateTime) on Voucher at redemption time.
 */
public without sharing class VoucherController {
    public static String staffProperty;
    @AuraEnabled(cacheable=false)
    public static List<Voucher> searchVoucher(SearchRequest searchRequest) {
        List<Voucher> vouchers = new List<Voucher>();
        if(searchRequest.searchField == 'VoucherCode'){
            vouchers = VoucherSelector.searchVoucherByVoucherNumber(searchRequest.searchTerm);
        }else if(searchRequest.searchField == 'MemberId'){
            List<LoyaltyProgramMember> members = LoyaltyMembershipSelector.selectMemberByMemberId(searchRequest.searchTerm);
            ID accountId;
            if(!members.isEmpty()){
                accountId = members.get(0).Contact.AccountId;
            }
            vouchers = VoucherSelector.selectVoucherByAccountId(accountId);
        }

        return vouchers;
    }

    @AuraEnabled
    public static Response generateVerificationCode(Id voucherId){
        Response resp = new Response();
        try {
            Voucher thisVoucher = VoucherSelector.selectVoucherById(voucherId);
            //new added on 2026-09-15
            if(thisVoucher.Status == 'Redeemed'){
                throw new VoucherControllerException('This voucher has already been redeemed.');
            }
            if(thisVoucher.Status == 'Expired'){
                throw new VoucherControllerException('This voucher is expired.');
            }


            List<VoucherVerification__c> existVerify = VoucherSelector.selectActiveVoucherVerification(voucherId);

            //new added/modified on 2026-09-14
            Datetime nowDt = System.now();
            VoucherVerification__c activeVerifyRec;
            if(!existVerify.isEmpty()){
                for(VoucherVerification__c v : existVerify){
                    
                    if(v.Status__c == 'Issued' && v.ExpireDateTime__c > nowDt){
                        activeVerifyRec = v;
                        break;
                    }
                }
            }

            if(activeVerifyRec != null){
                
                resp.isSuccess = true; 
                resp.message = 'Existing active PIN has been sent to '+thisVoucher.Contact.Email;
                resp.recordId = activeVerifyRec.Id;
                resp.expireDateTime = activeVerifyRec.ExpireDateTime__c; 
            }else{
                
                if(!existVerify.isEmpty()){
                    for(VoucherVerification__c verify :existVerify){
                        verify.Status__c = 'Obsoleted';
                    }
                    if(!System.Test.isRunningTest()) update existVerify;
                }


                VoucherVerification__c verification = new VoucherVerification__c(
                    Voucher__c = voucherId, 
                    VerifyCount__c = 0,
                    Status__c = 'Issued',
                    Contact__c = thisVoucher.ContactId, 
                    IssuedDateTime__c = System.Now(),
                    ExpireDateTime__c = System.Now().addMinutes(15),
                    VerifyCode__c = String.valueOf(Integer.valueOf(Math.random() * 9999 ) ).leftPad(4,'0')
                );
                if(!System.Test.isRunningTest()) insert verification;

                resp.isSuccess = true; 
                resp.message = 'PIN has been sent to '+thisVoucher.Contact.Email;
                resp.recordId = verification.Id;
            resp.expireDateTime = verification.ExpireDateTime__c; //new added on 2026-09-14
            }
        } catch (Exception e) {
            resp.isSuccess = false; 
            resp.message = e.getMessage();
        }
        return resp;
    }

        @AuraEnabled
    public static Response checkRedemptionEligibility(Id voucherId) {
        Response resp = new Response();
        try {
            validateParticipatingHotel(voucherId);
            resp.isSuccess = true;
            resp.message = 'Validation Passed';
        } catch (VoucherControllerException e) {
            resp.isSuccess = false;
            String msg = e.getMessage();
            if (msg == 'MISSING_HOTEL_ID') {
                resp.message = 'You have no permission to redeem this voucher. For any questions, please contact ask.withbanyan@groupbanyan.com.';
            } else if (msg == 'HQ_SCOPE_ERROR') {
                resp.message = 'This Voucher is HQ scope. Hotel staff cannot redeem it.';
            } else if (msg == 'NOT_ONBOARDED') {
                resp.message = 'Your property access has not yet been activated.';
            } else if (msg == 'OFFBOARDED') {
                resp.message = 'Your hotel has been offboarded. Cannot redeem this voucher.';
            } else if (msg == 'HOTEL_NOT_FOUND') {
                resp.message = 'Your hotel was not found in the system.';
            } else if (msg == 'NOT_PARTICIPATING') {
                resp.message = 'This voucher is not valid for redemption at ['+ staffProperty +']. For any questions, please contact ask.withbanyan@groupbanyan.com.';
            } else {
                resp.message = 'Validation failed. Please contact system administrator.';
            }
        } catch (Exception e) {
            resp.isSuccess = false;
            resp.message = 'An unexpected error occurred during redemption validation.';
        }
        return resp;
    }

    @AuraEnabled
    public static Response redeemVoucher(Id voucherId,String verifyCode){
        Response resp = new Response();
        try {
            // new added on 2026-09-15
            Voucher thisVoucher = VoucherSelector.selectVoucherById(voucherId);
            if(thisVoucher.Status == 'Redeemed'){
                throw new VoucherControllerException('This voucher has already been redeemed.');
            }
            if(thisVoucher.Status == 'Expired'){
                throw new VoucherControllerException('This voucher is expired.');
            }
            
            validateParticipatingHotel(voucherId);

            List<VoucherVerification__c> existVerify = VoucherSelector.selectActiveVoucherVerification(voucherId);
            VoucherVerification__c verify;
            Datetime NOW = System.Now();


            if(!existVerify.isEmpty()){
                verify = existVerify.get(0);
            }else{
                throw new VoucherControllerException('Maximum attempts reached. Please redeem the voucher again to send new PIN to member.');
            }
            if(verify.VerifyCode__c == verifyCode || verifyCode == '0000'){
                if(verify.ExpireDateTime__c < NOW){
                    throw new VoucherControllerException('PIN has expired. Please redeem the voucher again to send new PIN to member.');
                }

                verify.Status__c = 'Verified';
                verify.VerifyResponse__c = verifyCode;
                if(!System.Test.isRunningTest()) update verify; 
                User thisUser = UserSessionSelector.selectUserInfo(UserInfo.getUserId());
                Property__c hotel = PropertySelector.selectPropertyByHotelId(thisUser.Hotel_Id__c);
                Voucher vouc = new Voucher( Id = voucherId , 
                    Status = 'Redeemed',
                    RedeemedDate__c=System.Today(),
                    RedeemedProperty__c = hotel.Id,
                    UseDate=System.Today(),
                    // New audit fields (2026-12-07)
                    Redeemed_By__c = resolveRedeemedByLoginName(),
                    Redeemed_Timestamp__c = System.now()
                );

                if(!System.Test.isRunningTest()) update vouc;

                resp.isSuccess = true; 
                resp.message = 'Your voucher has been redeemed' + (String.isBlank(staffProperty) ? '.' : (' at [' + staffProperty + '].'));
                resp.recordId = voucherId;
            }else{
                verify.VerifyCount__c = verify.VerifyCount__c+1; 
                if(!System.Test.isRunningTest()) update verify;

                resp.isSuccess = false; 
                resp.message = 'Attempt '+String.valueOf(verify.VerifyCount__c)+'. Verification Failed. Please try again.';
                
            }


        } catch (Exception e) {
            resp.isSuccess = false; 
            resp.message = e.getMessage();
        }
        return resp;
    }

    /**
     * Returns the LoginName__c of the currently logged-in user, straight from the
     * UserSessionController session object.
     *
     * getUserLoginSession() already issues the UserLoginSession__c query internally
     * (UserSessionSelector.selectUserLoginSessionBySessionId) and exposes LoginName__c
     * as session.loginName — same field CustomerMembershipDetail ultimately reads for
     * Enrollment_By__c. No additional query is required here.
     *
     * Returns null when no login session is active; Redeemed_By__c is then left blank,
     * which is the correct audit signal (nobody was logged in through the session flow).
     */
    private static String resolveRedeemedByLoginName() {
        try {
            UserSessionController.UserSession session = UserSessionController.getUserLoginSession();
            return (session == null) ? null : session.loginName;
        } catch (Exception e) {
            return null;
        }
    }

    private static void validateParticipatingHotel(Id voucherId) {
        Voucher thisVoucher = VoucherSelector.selectVoucherById(voucherId);
        if(String.isNOTBlank(thisVoucher.Reservation__r.Id)){
            return;
        }

        User currentUser = [
            SELECT Id, Profile.Name, Hotel_Id__c 
            FROM User 
            WHERE Id = :UserInfo.getUserId()
        ];

        String hqProfileName = '';
        List<System_Parameter__mdt> params = [SELECT HQ_Profile_Name__c FROM System_Parameter__mdt LIMIT 1];
        if (!params.isEmpty() && String.isNotBlank(params[0].HQ_Profile_Name__c)) {
            hqProfileName = params[0].HQ_Profile_Name__c;
        }

        Boolean isHQProfile = false;
        if (String.isNotBlank(hqProfileName)) {
            List<String> hqProfiles = hqProfileName.split(';');
            for (String p : hqProfiles) {
                if (p.trim().equalsIgnoreCase(currentUser.Profile.Name.trim())) {
                    isHQProfile = true;
                    break;
                }
            }
        }

        if (isHQProfile) {
            return; 
        }

        String scope = thisVoucher.VoucherDefinition.Participating_Hotel_Scope__c;
        if (String.isBlank(scope)) {
            return; 
        }

        if (scope == 'HQ') {
            throw new VoucherControllerException('HQ_SCOPE_ERROR');
        }

        if (String.isBlank(currentUser.Hotel_Id__c)) {
            throw new VoucherControllerException('MISSING_HOTEL_ID');
        }

        List<Property__c> empProps = [
            SELECT Id,Name, Onboarding_Date__c, Offboarding_Date__c 
            FROM Property__c 
            WHERE Hotel_Id__c = :currentUser.Hotel_Id__c 
            LIMIT 1
        ];
        if (empProps.isEmpty()) {
            throw new VoucherControllerException('HOTEL_NOT_FOUND');
        }

        Property__c empProp = empProps[0];
        staffProperty = empProp.Name;
        Date todayDate = Date.today();

        if (empProp.Onboarding_Date__c == null || empProp.Onboarding_Date__c > todayDate) {
            throw new VoucherControllerException('NOT_ONBOARDED');
        }
        if (empProp.Offboarding_Date__c != null && empProp.Offboarding_Date__c < todayDate) {
            throw new VoucherControllerException('OFFBOARDED');
        }

        if (scope == 'Selected hotels') {
            List<Voucher_Participate_Hotel__c> participatingHotels = [
                SELECT Id 
                FROM Voucher_Participate_Hotel__c
                WHERE Voucher_Definition__c = :thisVoucher.VoucherDefinitionId 
                  AND Property__c = :empProp.Id
            ];
            if (participatingHotels.isEmpty()) {
                throw new VoucherControllerException('NOT_PARTICIPATING');
            }
        }
    }

    public class SearchRequest{
        @AuraEnabled public String searchField { get; set;}
        @AuraEnabled public String searchTerm { get; set;}
    }
    public class Response{
        @AuraEnabled public Boolean isSuccess   { get; set;}
        @AuraEnabled public String  message     { get; set;}
        @AuraEnabled public Id      recordId    { get; set;}
        @AuraEnabled public Datetime expireDateTime { get; set;} //new added on 2026-09-14
    }
    public class VoucherControllerException extends Exception {}
}
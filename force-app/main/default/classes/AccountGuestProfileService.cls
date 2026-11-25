/**
 * Service class for guest profile processing business logic.
 * Handles account matching, deduplication, and guest profile creation/updates.
 *
 * History:
 * 2026-06-17: DigitalAlchemy
 * Added matchGuestForReservation for ReservationService delegation.
 *
 * 2026-07-15: DigitalAlchemy
 * Guest-matching rework (Weber): added Phone + FirstName + LastName member match
 * (Priority 2.5) to both the reservation chain (matchGuestForReservation) and the
 * profile-sync chain (processGuestProfile) so members booking or syncing with a
 * phone number and no email/member ID resolve to their member account instead of
 * feeding a duplicate non-member profile.
 *
 * 2026-07-15: DigitalAlchemy
 * matchGuestForReservation now populates ReservationGuestResult.matchedAccount on
 * non-member matches (P3 via Account__r, P4/P5 via selectNonMemberAccount) for the
 * guest phone-tracking stamp-only-when-blank rule in ReservationService.
 * 
 * 2026-09-22: DigitalAlchemy
 * Add member phone/email guard to block PersonMobilePhone/PersonEmail updates for Banyan members .
 * 
 */
public with sharing class AccountGuestProfileService {

    // ─── Constants ───────────────────────────────────────────────────────
    private static final String ERROR_NULL_REQUEST = 'Account request cannot be null.';
    private static final String ERROR_NULL_ACCOUNT = 'Account cannot be null.';
    private static final String GUEST_PMS_ID_KEY_SUFFIX = '_GST';

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Processes a guest profile request by matching, creating, or updating accounts
     * @param requestBody The account request containing customer data
     * @param isNewRecord Output parameter indicating if this is a new record
     * @return The processed Account record with Id populated
     * @throws AccountGuestProfileServiceException if processing fails
     */
    public static Account processGuestProfile(AccountListener.AccountRequest requestBody) {
        if (requestBody == null || requestBody.customer == null) {
            throw new AccountGuestProfileServiceException(ERROR_NULL_REQUEST);
        }

        Account thisAccount = constructAccount(requestBody);
        
        // Check blacklist and move to Original fields if validation fails
        thisAccount = AccountBlacklistValidator.checkBlacklist(thisAccount, requestBody);
        
        // Attempt to match existing Banyan members
        List<Account> banyanMembers = AccountSelector.selectPersonAccountByFullNameAndEmail(
            thisAccount.FirstName, 
            thisAccount.LastName, 
            thisAccount.PersonEmail, 
            true
        );

        Boolean isNewRecord = true;
        Boolean matchedAsMember = false; //added on 20260922
        String currentEmailAddress = '';
        String currentPhoneNumber = '';

        if (banyanMembers.isEmpty()) {
            // Phone + FirstName + LastName member match (Weber 2026-07-15) — profile-sync parity
            // with the reservation chain, so a member profile event without an email still
            // resolves to the member account instead of maintaining a duplicate non-member.
            Account memberByPhone = matchMemberByPhoneAndFullName(
                thisAccount.FirstName,
                thisAccount.LastName,
                new Set<String>{thisAccount.PersonMobilePhone}
            );
            if (memberByPhone != null) {
                banyanMembers = new List<Account>{memberByPhone};
            }
        }

        if (!banyanMembers.isEmpty()) {
            isNewRecord = false;
            matchedAsMember = true; //added on 20260922
            thisAccount.Id = banyanMembers[0].Id;
            thisAccount.withBanyanMembership__pc = banyanMembers[0].withBanyanMembership__pc;
            currentEmailAddress = banyanMembers[0].PersonEmail;
            currentPhoneNumber = banyanMembers[0].PersonMobilePhone;
        } else {
            // Attempt deduplication matching
            MatchResult matchResult = matchExistingGuest(thisAccount, requestBody);
            if (matchResult.accountId != null) {
                isNewRecord = false;
                thisAccount.Id = matchResult.accountId;
                currentEmailAddress = matchResult.emailAddress;
                currentPhoneNumber = matchResult.phoneNumber;
            }
        }

        // Preserve existing contact info if new values are null
        // update 20260922: if member already then not allowed to update PersonEmail
        thisAccount.PersonEmail = matchedAsMember
            ? currentEmailAddress
            : (currentEmailAddress != '' && thisAccount.PersonEmail == null 
                ? currentEmailAddress 
                : thisAccount.PersonEmail);

        
        // update 20260922: if member already then not allowed to update PersonMobilePhone
        thisAccount.PersonMobilePhone = matchedAsMember 
            ? currentPhoneNumber 
            : (currentPhoneNumber != '' && thisAccount.PersonMobilePhone == null 
                ? currentPhoneNumber 
                : thisAccount.PersonMobilePhone);

        // Validate birthdate
        if (thisAccount.PersonBirthdate != null && 
            (thisAccount.PersonBirthdate.year() < 1700 || thisAccount.PersonBirthdate.year() > 4000)) {
            thisAccount.PersonBirthdate = null;
        }

        return thisAccount;
    }

    /**
     * Matches a guest account for an incoming reservation using the 7-step priority chain:
     *   0   – Manual Audit: trust existing audited link; always qualifies the reservation.
     *   1   – MemberID: look up by Banyan membership number.
     *   2   – Name + Email member match.
     *   2.5 – Phone + FirstName + LastName member match (Weber 2026-07-15).
     *   3   – Non-member PMS ID match (cross-hotel-instance).
     *   4   – Email + FirstName ContactPoint match.
     *   5   – Phone + LastName ContactPoint match.
     * Steps 3–5 tie-break multiple non-member matches by Account CreatedDate DESC (newest wins).
     *
     * Returns null guestId when no match is found — caller is responsible for creating a new guest.
     *
     * @param req Reservation guest context built from reservation fields
     * @return ReservationGuestResult with guestId, isMember, foundViaPMSId, and qualifyReservation
     */
    public static GuestManagementService.ReservationGuestResult matchGuestForReservation(
        GuestManagementService.ReservationGuestRequest req
    ) {
        GuestManagementService.ReservationGuestResult result = new GuestManagementService.ReservationGuestResult();

        // Priority 0: Manual Audit — trust existing audited link; always qualifies.
        if (req.isManualAudit && req.existingGuestId != null) {
            result.guestId = req.existingGuestId;
            result.qualifyReservation = true;
            Account audited = AccountSelector.selectAccountById(req.existingGuestId);
            result.isMember = audited.Id != null && audited.withBanyanMembership__pc != null;
            return result;
        }

        // Priority 1: MemberID — direct lookup by Banyan membership number.
        if (req.membershipNumber != null) {
            List<Account> byMember = AccountSelector.selectMemberByMembershipNumber(req.membershipNumber);
            if (!byMember.isEmpty()) {
                result.guestId = byMember[0].Id;
                result.isMember = true;
                result.qualifyReservation = true;
                return result;
            }
        }

        // Priority 2: Name + Email member match.
        List<Account> banyanMembers = AccountSelector.selectPersonAccountByFullNameAndEmail(
            req.firstName, req.lastName, req.email, true
        );
        if (!banyanMembers.isEmpty()) {
            result.guestId = banyanMembers[0].Id;
            result.isMember = true;
            result.qualifyReservation = true;
            return result;
        }

        // Priority 2.5: Phone + FirstName + LastName member match (Weber 2026-07-15) —
        // members booking by phone with no email or membership ID still resolve to their
        // member account instead of falling into the non-member waterfall.
        Account memberByPhone = matchMemberByPhoneAndFullName(
            req.firstName, req.lastName, new Set<String>{req.phone, req.phoneFormatted}
        );
        if (memberByPhone != null) {
            result.guestId = memberByPhone.Id;
            result.isMember = true;
            result.qualifyReservation = true;
            return result;
        }

        // Priority 3+: Non-member fallbacks — build PMS ID set across hotel instances.
        Set<String> possiblePMSIds = buildPossiblePMSIdsFromReservation(req);

        // Priority 3: PMS ID match.
        List<GuestPMSId__c> pmsIds = AccountSelector.selectNonMemberGuestPMSIds(possiblePMSIds);
        if (!pmsIds.isEmpty()) {
            result.guestId = pmsIds[0].Account__c;
            result.foundViaPMSId = true;
            // Snapshot of the matched account's contact data (queried via Account__r) —
            // lets ReservationService apply the stamp-phone-only-when-blank rule.
            result.matchedAccount = pmsIds[0].Account__r;
            return result;
        }

        // Priority 4: Email + FirstName ContactPoint match.
        Set<Id> accountIds = new Set<Id>();
        List<ContactPointEmail> emails = AccountSelector.selectContactPointEmailWithFirstName(
            new Set<String>{req.email, req.emailFormatted}, req.firstName
        );
        if (!emails.isEmpty()) {
            for (ContactPointEmail e : emails) accountIds.add(e.ParentId);
        }

        // Priority 5: Phone + LastName ContactPoint match.
        if (accountIds.isEmpty()) {
            List<ContactPointPhone> phones = AccountSelector.selectContactPointPhoneWithLastName(
                new Set<String>{req.phone, req.phoneFormatted}, req.lastName
            );
            if (!phones.isEmpty()) {
                for (ContactPointPhone p : phones) accountIds.add(p.ParentId);
            }
        }

        if (!accountIds.isEmpty()) {
            List<Account> accounts = AccountSelector.selectNonMemberAccount(accountIds);
            if (!accounts.isEmpty()) {
                result.guestId = accounts[0].Id;
                result.matchedAccount = accounts[0];
            }
        }

        return result;
    }

    /**
     * Constructs an Account record from the request body
     * @param requestBody The account request data
     * @return Account record populated with data from request
     */
    public static Account constructAccount(AccountListener.AccountRequest requestBody) {
        if (requestBody == null || requestBody.customer == null) {
            throw new AccountGuestProfileServiceException(ERROR_NULL_REQUEST);
        }

        Account thisAccount = requestBody.customer;
        
        // Process primary email
        if (requestBody.emails != null && !requestBody.emails.isEmpty()) {
            for (ContactPointEmail email : requestBody.emails) {
                if (email.isPrimary) {
                    thisAccount.PersonEmail = email.EmailFormatted__c != null && 
                                              email.EmailAddress != email.EmailFormatted__c 
                        ? email.EmailFormatted__c 
                        : email.EmailAddress;
                    break;
                }
            }
        }

        // Process primary phone
        if (requestBody.phones != null && !requestBody.phones.isEmpty()) {
            for (ContactPointPhone phone : requestBody.phones) {
                if (phone.isPrimary) {
                    thisAccount.PersonMobilePhone = phone.PhoneNumberFormatted__c != null && 
                                                    phone.TelephoneNumber != phone.PhoneNumberFormatted__c 
                        ? phone.PhoneNumberFormatted__c 
                        : phone.TelephoneNumber;
                    break;
                }
            }
        }

        // Process primary address
        if (requestBody.addresses != null && !requestBody.addresses.isEmpty()) {
            for (AccountListener.AddressInfo address : requestBody.addresses) {
                if (address.isPrimary) {
                    thisAccount.City__c = address.cityName;
                    thisAccount.Address_1__c = address.address1;
                    thisAccount.Address_2__c = address.address2;
                    thisAccount.Country_Code__c = address.countryCode;
                    thisAccount.Nationality__pc = address.countryCode;
                    thisAccount.State_Province_Code__c = address.state;
                    break;
                }
            }
        }

        return thisAccount;
    }

    // ─── Private Helpers ─────────────────────────────────────────────────

    /**
     * Matches a Banyan member by exact phone + first name + last name (Weber 2026-07-15).
     * Checks Account.PersonMobilePhone first, then falls back to ContactPointPhone records —
     * member phones may live on either depending on the enrollment channel.
     * Multiple matches tie-break by Account CreatedDate DESC (newest member account wins).
     *
     * @param firstName Exact first name (blank skips the match entirely)
     * @param lastName Exact last name (blank skips the match entirely)
     * @param phoneCandidates Raw and formatted phone values; nulls/blanks are filtered out
     * @return The matched member Account, or null when no member matches
     */
    private static Account matchMemberByPhoneAndFullName(String firstName, String lastName, Set<String> phoneCandidates) {
        Set<String> phones = new Set<String>();
        for (String phone : phoneCandidates) {
            if (String.isNotBlank(phone)) {
                phones.add(phone);
            }
        }
        if (phones.isEmpty() || String.isBlank(firstName) || String.isBlank(lastName)) {
            return null;
        }

        // Direct match on Account.PersonMobilePhone
        List<Account> membersByPhone = AccountSelector.selectMemberByFullNameAndPhone(firstName, lastName, phones);
        if (!membersByPhone.isEmpty()) {
            return membersByPhone[0];
        }

        // Fallback: match via ContactPointPhone, then keep member parents only
        List<ContactPointPhone> contactPhones = AccountSelector.selectContactPointPhoneWithFullName(phones, firstName, lastName);
        if (!contactPhones.isEmpty()) {
            Set<Id> parentIds = new Set<Id>();
            for (ContactPointPhone contactPhone : contactPhones) {
                parentIds.add(contactPhone.ParentId);
            }
            List<Account> memberParents = AccountSelector.selectMemberAccount(parentIds);
            if (!memberParents.isEmpty()) {
                return memberParents[0];
            }
        }

        return null;
    }

    /**
     * Attempts to match an existing guest account using PMS ID, email, or phone
     * @param thisAccount The account to match
     * @param requestBody The request body containing guest data
     * @return MatchResult containing matched account details
     */
    private static MatchResult matchExistingGuest(Account thisAccount, AccountListener.AccountRequest requestBody) {
        MatchResult result = new MatchResult();

        // Get possible PMS IDs across hotel instances
        Set<String> possiblePMSIds = buildPossiblePMSIds(requestBody);

        // Priority 1: Match by PMS ID
        List<GuestPMSId__c> pmsIds = AccountSelector.selectNonMemberGuestPMSIds(possiblePMSIds);
        if (!pmsIds.isEmpty()) {
            result.accountId = pmsIds[0].Account__c;
            result.emailAddress = pmsIds[0].Account__r.PersonEmail;
            result.phoneNumber = pmsIds[0].Account__r.PersonMobilePhone;
            return result;
        }

        // Priority 2: Match by email
        Set<Id> accountIds = new Set<Id>();
        if (String.isNotBlank(thisAccount.PersonEmail)) {
            List<ContactPointEmail> emails = AccountSelector.selectContactPointEmailWithFirstName(
                new Set<String>{thisAccount.PersonEmail}, 
                thisAccount.FirstName
            );
            if (!emails.isEmpty()) {
                for (ContactPointEmail email : emails) {
                    accountIds.add(email.ParentId);
                }
            }
        }

        // Priority 3: Match by phone number
        if (accountIds.isEmpty() && String.isNotBlank(thisAccount.PersonMobilePhone)) {
            List<ContactPointPhone> phones = AccountSelector.selectContactPointPhoneWithLastName(
                new Set<String>{thisAccount.PersonMobilePhone}, 
                thisAccount.LastName
            );
            if (!phones.isEmpty()) {
                for (ContactPointPhone phone : phones) {
                    accountIds.add(phone.ParentId);
                }
            }
        }

        // Get the matched account
        if (!accountIds.isEmpty()) {
            List<Account> accounts = AccountSelector.selectNonMemberAccount(accountIds);
            if (!accounts.isEmpty()) {
                result.accountId = accounts[0].Id;
                result.emailAddress = accounts[0].PersonEmail;
                result.phoneNumber = accounts[0].PersonMobilePhone;
            }
        }

        return result;
    }

    /**
     * Builds set of possible PMS IDs across hotel instances
     * @param requestBody The request body containing hotel and guest information
     * @return Set of possible PMS ID keys
     */
    private static Set<String> buildPossiblePMSIds(AccountListener.AccountRequest requestBody) {
        Set<String> possiblePMSIds = new Set<String>();

        if (requestBody.customer.Guest_Id_PMS__c == null || 
            requestBody.customer.hotel_Id__pc == null) {
            return possiblePMSIds;
        }

        Property__c hotelInstance = PropertySelector.selectPropertyByHotelId(
            requestBody.customer.hotel_Id__pc
        );
        
        if (hotelInstance == null) {
            possiblePMSIds.add(requestBody.customer.hotel_Id__pc + '_' + 
                             requestBody.customer.Guest_Id_PMS__c);
            return possiblePMSIds;
        }

        List<Property__c> hotels = PropertySelector.selectPropertyByInstanceId(
            hotelInstance.PMSInstance__c
        );

        for (Property__c eachHotel : hotels) {
            String pmsId = eachHotel.Hotel_Id__c + '_' + requestBody.customer.Guest_Id_PMS__c;
            possiblePMSIds.add(pmsId);

            // Also query possible cloned GuestPMSId
            String clonedPMSId = pmsId + GUEST_PMS_ID_KEY_SUFFIX;
            possiblePMSIds.add(clonedPMSId);
        }

        if (possiblePMSIds.isEmpty()) {
            possiblePMSIds.add(requestBody.customer.hotel_Id__pc + '_' + 
                             requestBody.customer.Guest_Id_PMS__c);
        }

        return possiblePMSIds;
    }

    /**
     * Builds the set of possible PMS ID keys for a reservation across all hotels in the same PMS instance.
     * Mirrors buildPossiblePMSIds() but accepts a ReservationGuestRequest instead of AccountRequest.
     */
    private static Set<String> buildPossiblePMSIdsFromReservation(
        GuestManagementService.ReservationGuestRequest req
    ) {
        Set<String> ids = new Set<String>();
        if (req.guestIdPMS == null || req.hotelId == null) return ids;

        Property__c hotelInstance = PropertySelector.selectPropertyByHotelId(req.hotelId);
        if (hotelInstance == null || hotelInstance.Id == null) {
            ids.add(req.hotelId + '_' + req.guestIdPMS);
            return ids;
        }

        List<Property__c> hotels = PropertySelector.selectPropertyByInstanceId(hotelInstance.PMSInstance__c);
        for (Property__c h : hotels) {
            String key = h.Hotel_Id__c + '_' + req.guestIdPMS;
            ids.add(key);
            ids.add(key + '_GST');
        }
        if (ids.isEmpty()) {
            ids.add(req.hotelId + '_' + req.guestIdPMS);
        }
        return ids;
    }

    // ─── Inner Classes ───────────────────────────────────────────────────

    /**
     * Wrapper for account matching results
     */
    private class MatchResult {
        public Id accountId;
        public String emailAddress;
        public String phoneNumber;

        public MatchResult() {
            this.accountId = null;
            this.emailAddress = '';
            this.phoneNumber = '';
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────

    /**
     * Custom exception for AccountGuestProfileService errors
     */
    public class AccountGuestProfileServiceException extends Exception {}
}
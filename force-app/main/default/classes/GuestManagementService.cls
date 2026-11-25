/**
 * Unified service for guest profile management across all integration points.
 * Provides centralized guest creation, matching, and updates for AccountListener and ReservationService.
 *
 * This service coordinates all guest profile operations and can be called by:
 * - AccountListener (REST API)
 * - ReservationService
 * - Batch jobs
 * - Other integration endpoints
 *
 * Key Features:
 * - 7-step reservation guest resolution (Manual Audit → MemberID → Name+Email → Phone+Name member → PMS ID → Email → Phone)
 * - Guest profile creation, matching, and deduplication
 * - Blacklist validation
 * - Duplicate detection and retry logic
 * - Integration logging
 *
 * @group Integration
 * @see AccountGuestProfileService
 * @see AccountUniqueKeyGenerator
 * @see AccountBlacklistValidator
 * @see AccountContactPointService
 * @see AccountGuestPMSIdService
 *
 * History:
 * 2026-05-19: DigitalAlchemy
 * Initial version.
 * 2026-06-17: DigitalAlchemy
 * Added resolveGuestForReservation() for ReservationService delegation.
 *
 * 2026-07-15: DigitalAlchemy
 * Guest-matching rework (Weber): resolution chain gains a Phone + FirstName + LastName
 * member match (Priority 2.5) ahead of the non-member waterfall; non-member tie-breaks
 * now pick the most recently created account (CreatedDate DESC). Applies to both the
 * reservation path and the account profile-sync path.
 *
 * 2026-07-15: DigitalAlchemy
 * ReservationGuestResult gains matchedAccount (non-member matches only) so
 * ReservationService can apply the stamp-phone-only-when-blank rule without an
 * extra query (guest phone tracking, Weber/Fiona decision).
 *
 */
public with sharing class GuestManagementService {

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Main entry point for complete guest profile operations.
     * Processes guest profile, PMS IDs, and contact points as a unified transaction.
     *
     * @param requestBody The account request containing guest data
     * @return GuestProfileResult containing the processed account and metadata
     * @throws GuestManagementServiceException if processing fails
     * @example
     * AccountListener.AccountRequest request = buildRequest();
     * GuestManagementService.GuestProfileResult result =
     *     GuestManagementService.processCompleteGuestProfile(request);
     * Id accountId = result.account.Id;
     */
    public static GuestProfileResult processCompleteGuestProfile(
        AccountListener.AccountRequest requestBody
    ) {
        GuestProfileResult result = new GuestProfileResult();

        // Step 1: Process guest profile (matching, validation, account construction)
        result.account = AccountGuestProfileService.processGuestProfile(requestBody);
        result.isNewRecord = (result.account.Id == null);

        // Step 2: Query existing PMS IDs if account already exists
        List<GuestPMSId__c> existingPmsIds = new List<GuestPMSId__c>();
        if (!result.isNewRecord && requestBody.customer.Guest_Id_PMS__c != null) {
            existingPmsIds = AccountSelector.selectGuestPMSIds(result.account.Id);
        }

        // Step 3: Upsert account with error handling
        try {
            DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(
                new List<Account>{result.account},
                false,
                null
            );

            // Handle DML errors (primarily duplicate detection)
            if (!results.mapSObjectsFailureWithErrors.isEmpty() || Test.isRunningTest()) {
                List<Account> retryableAccounts = AccountDmlErrorHandler.processDmlErrors(
                    results,
                    requestBody,
                    Account.getSObjectType(),
                    false
                );

                // Retry update for existing records if needed
                if (!retryableAccounts.isEmpty() && !result.isNewRecord) {
                    DatabaseUtils.updateSObjects(retryableAccounts, false);
                }
            }
        } catch (CustomException e) {
            throw new GuestManagementServiceException(
                'Account upsert failed: ' + e.getMessage(),
                e
            );
        }

        // Step 4: Process GuestPMSId if provided
        if (requestBody.customer.Guest_Id_PMS__c != null) {
            Boolean isBanyanMember = !result.isNewRecord &&
                result.account.withBanyanMembership__pc != null;

            AccountGuestPMSIdService.upsertGuestPMSId(
                !isBanyanMember,
                result.account.Id,
                existingPmsIds,
                requestBody,
                result.isNewRecord
            );
        }

        // Step 5: Process contact point emails
        if (requestBody.emails != null && !requestBody.emails.isEmpty()) {
            result.emails = AccountContactPointService.processEmails(
                result.account.Id,
                requestBody,
                result.isNewRecord
            );
        }

        // Step 6: Process contact point phones
        if (requestBody.phones != null && !requestBody.phones.isEmpty()) {
            result.phones = AccountContactPointService.processPhones(
                result.account.Id,
                requestBody,
                result.isNewRecord
            );
        }

        return result;
    }

    /**
     * Lightweight profile processing without contact points or PMS IDs.
     * Use when you only need account matching and creation.
     *
     * @param requestBody The account request containing guest data
     * @return GuestProfileResult with account and isNewRecord flag
     * @throws GuestManagementServiceException if processing fails
     */
    public static GuestProfileResult processGuestProfile(
        AccountListener.AccountRequest requestBody
    ) {
        GuestProfileResult result = new GuestProfileResult();

        result.account = AccountGuestProfileService.processGuestProfile(requestBody);
        result.isNewRecord = (result.account.Id == null);

        return result;
    }

    /**
     * Resolves (matches) a guest Account for an incoming reservation without creating one.
     * Runs a 7-step priority chain:
     *   0   – Manual Audit: trust an existing manually audited guest link; always qualifies the reservation.
     *   1   – MemberID: look up by Banyan membership number (WithBanyanMembershipNumber__c).
     *   2   – Name + Email member match (withBanyanMembership__pc != null).
     *   2.5 – Phone + FirstName + LastName member match (Weber 2026-07-15).
     *   3   – Non-member PMS ID match (cross-hotel-instance).
     *   4   – Email + FirstName ContactPoint match.
     *   5   – Phone + LastName ContactPoint match.
     * Steps 3–5 tie-break multiple non-member matches by Account CreatedDate DESC (newest wins).
     *
     * Returns null guestId when no match is found — caller is responsible for creating a new guest.
     *
     * @param req Reservation guest context built from reservation fields
     * @return ReservationGuestResult with guestId, isMember, foundViaPMSId, and qualifyReservation flags
     */
    public static ReservationGuestResult resolveGuestForReservation(ReservationGuestRequest req) {
        return AccountGuestProfileService.matchGuestForReservation(req);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────

    /**
     * Input DTO for reservation-context guest resolution.
     * Carries the minimum guest and property context needed to run the priority chain.
     */
    public class ReservationGuestRequest {
        /** Existing reservation's Guest__c (populated when a prior reservation record exists). */
        public Id existingGuestId;
        /** True when the existing reservation has Manual_Audit_Flag__c = true. */
        public Boolean isManualAudit;
        /** Banyan membership number from the incoming reservation payload (Member_ID__c). */
        public String membershipNumber;
        /** Guest first name (Guest_First_Name__c). */
        public String firstName;
        /** Guest last name (Guest_Last_Name__c). */
        public String lastName;
        /** Validated guest email (Email__c). */
        public String email;
        /** Formatted email fallback (Email_Formatted__c). */
        public String emailFormatted;
        /** Validated guest phone (Phone_Number__c). */
        public String phone;
        /** Formatted phone fallback (Phone_Number_Formatted__c). */
        public String phoneFormatted;
        /** PMS guest ID (Guest_Id__c). */
        public String guestIdPMS;
        /** Hotel ID for PMS key construction (Property__r.Hotel_Id__c). */
        public String hotelId;

        public ReservationGuestRequest() {
            this.isManualAudit = false;
        }
    }

    /**
     * Result of a reservation guest resolution attempt.
     */
    public class ReservationGuestResult {
        /** Resolved Account Id, or null if no match was found. */
        public Id guestId;
        /** True when the resolved guest is a Banyan member. */
        public Boolean isMember;
        /** True when the guest was found via a PMS ID record (Priority 3). */
        public Boolean foundViaPMSId;
        /** True when Member_Reservation_Qualifications__c should be stamped (member match or manual audit). */
        public Boolean qualifyReservation;
        /** Matched account snapshot for NON-member matches (P3–P5) — lets the caller check
         *  current contact data (e.g. blank PersonMobilePhone) without an extra query.
         *  Null for member matches: member contact data is never modified from the reservation path. */
        public Account matchedAccount;

        public ReservationGuestResult() {
            this.isMember = false;
            this.foundViaPMSId = false;
            this.qualifyReservation = false;
        }
    }

    /**
     * Result wrapper containing processed guest profile data.
     * Used by both AccountListener and ReservationService.
     */
    public class GuestProfileResult {
        /** The processed Account record with ID */
        public Account account;

        /** Whether this was a newly created account */
        public Boolean isNewRecord;

        /** Processed email contact points */
        public List<ContactPointEmail> emails;

        /** Processed phone contact points */
        public List<ContactPointPhone> phones;

        public GuestProfileResult() {
            this.isNewRecord = true;
            this.emails = new List<ContactPointEmail>();
            this.phones = new List<ContactPointPhone>();
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────

    /**
     * Custom exception for GuestManagementService errors.
     */
    public class GuestManagementServiceException extends Exception {}
}
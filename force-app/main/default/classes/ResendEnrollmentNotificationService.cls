/**
 * Service for manually re-sending enrollment email notifications via Marketing Cloud Journey Builder.
 * Triggers the existing JBSystemFlow_LoyaltyProgramMember by performing a controlled MemberStatus
 * toggle (Pending Activation → Inactive → Pending Activation), which satisfies the flow's
 * state-change condition and re-fires the JB enrollment event.
 *
 * This service can be called by:
 * - membershipDetail LWC (Resend Notification button)
 * - resendMemberNotification LWC (Quick Action on LoyaltyProgramMember record page)
 *
 * Key Features:
 * - Validates member is in Pending Activation state before toggling
 * - Validates Contact.Email is present before attempting re-send
 * - Uses LoyaltyMembershipSelector for queries and DatabaseUtils for DML
 * - Returns structured result for UI toast feedback
 *
 * @group Enrollment
 * @see EnrollmentUtils
 * @see CustomerMembershipDetail
 * @see LoyaltyMembershipSelector
 * @see DatabaseUtils
 *
 * History:
 * 2026-06-19: DigitalAlchemy
 * Initial version.
 *
 */
public with sharing class ResendEnrollmentNotificationService {

    // ─── Public API ──────────────────────────────────────────────────────────

    @AuraEnabled
    public static NotificationResult resendNotification(Id loyaltyMemberId) {
        try {
            LoyaltyProgramMember member = LoyaltyMembershipSelector.selectLoyaltyProgramMemberByMemberId(loyaltyMemberId);
            if (member.Id == null) {
                throw new ResendEnrollmentNotificationServiceException('Member record not found.');
            }
            validateMember(member);
            toggleMemberStatus(member);
            return new NotificationResult(true, 'Enrollment notification re-sent successfully.');
        } catch (ResendEnrollmentNotificationServiceException ex) {
            return new NotificationResult(false, ex.getMessage());
        } catch (Exception ex) {
            return new NotificationResult(false, 'An unexpected error occurred: ' + ex.getMessage());
        }
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    private static void validateMember(LoyaltyProgramMember member) {
        if (member.MemberStatus != 'Pending Activation') {
            throw new ResendEnrollmentNotificationServiceException(
                'Notification can only be re-sent for members with Pending Activation status. Current status: ' + member.MemberStatus
            );
        }
        if (String.isBlank(member.Contact.Email)) {
            throw new ResendEnrollmentNotificationServiceException(
                'Cannot send notification: no email address found on the member\'s contact.'
            );
        }
    }

    // Toggles MemberStatus Pending Activation → Inactive → Pending Activation.
    // On the second update old_object.MemberStatus = 'Inactive', which flips the
    // JBSystemFlow state-change condition from false to true and re-fires the JB event.
    private static void toggleMemberStatus(LoyaltyProgramMember member) {
        member.MemberStatus = 'Inactive';
        DatabaseUtils.SObjectDmlResults toInactive = DatabaseUtils.updateSObjects(new List<LoyaltyProgramMember>{ member }, false);
        if (!toInactive.mapSObjectsFailureWithErrors.isEmpty()) throw new ResendEnrollmentNotificationServiceException('Failed to update member status to Inactive: ' + toInactive.mapSObjectsFailureWithErrors.values().get(0).get(0).getMessage());
        member.MemberStatus = 'Pending Activation';
        DatabaseUtils.SObjectDmlResults toPending = DatabaseUtils.updateSObjects(new List<LoyaltyProgramMember>{ member }, false);
        if (!toPending.mapSObjectsFailureWithErrors.isEmpty()) throw new ResendEnrollmentNotificationServiceException('Failed to restore member status to Pending Activation: ' + toPending.mapSObjectsFailureWithErrors.values().get(0).get(0).getMessage());
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    /**
     * Return wrapper for AuraEnabled callers.
     */
    public class NotificationResult {
        @AuraEnabled public Boolean success { get; set; }
        @AuraEnabled public String  message { get; set; }

        public NotificationResult(Boolean success, String message) {
            this.success = success;
            this.message = message;
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class ResendEnrollmentNotificationServiceException extends Exception {}
}
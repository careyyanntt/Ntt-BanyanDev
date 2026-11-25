/**
 * Compile-time constants for the LoyaltyProgramMember object.
 * Centralises the registration source-type picklist values, enrollment-source
 * literals and enroll-method defaults so no service or handler carries magic
 * strings for LPM registration tracking.
 *
 * This service can be called by:
 * - EnrollmentUtils
 * - VisaCardholderBatch
 *
 * Key Features:
 * - RegisterSourceType__c / LastRegisterSourceType__c picklist values
 * - Enrollment-source literals used for source-type derivation
 * - Enroll_Method__c default ('Email' — per BG only 'PMS - China' honours the payload value)
 *
 * @group Loyalty
 * @see EnrollmentUtils
 * @see VisaBatchUploadConstants
 *
 * History:
 * 2026-07-15: DigitalAlchemy
 * Initial version — registration source-type tracking per BG (RegisterSourceType__c,
 * the LastRegisterSource / LastRegisterSourceType / LastRegisterDate history fields,
 * and the generic Enroll_Method__c).
 * 2026-08-14: DigitalAlchemy
 * Added ENROL_SOURCE_MEMBER_PORTAL and ENROL_SOURCE_EVENT for the Member Portal
 * blank-RegisterSource default and unrecognized-property fallback (see
 * EnrollmentUtils.createLoyaltyProgramMember and RegistrationUserFactory.extractRegisterSource).
 *
 */
public with sharing class LoyaltyProgramMemberConstants {

    // ─── RegisterSourceType__c / LastRegisterSourceType__c picklist values ───
    public static final String SOURCE_TYPE_VISA         = 'Visa';
    public static final String SOURCE_TYPE_PMS_CHINA    = 'PMS - China';
    public static final String SOURCE_TYPE_PMS_NONCHINA = 'PMS - NonChina';

    // ─── Enrollment-source literals (RegisterSource__c values) ────────────────
    // 'Partner' lives in VisaBatchUploadConstants.ENROLL_SOURCE_PARTNER (Visa feature owns it).
    public static final String ENROL_SOURCE_PMS_CHINA     = 'PMS - China';
    public static final String ENROL_SOURCE_PMS_PREFIX    = 'PMS';
    public static final String ENROL_SOURCE_MEMBER_PORTAL = 'Member Portal';
    // Member Portal registration attributes are guest-typed and can carry a code that
    // isn't a real Property__c.Hotel_Id__c (e.g. an event kiosk code) — when
    // EnrollmentUtils.createLoyaltyProgramMember can't resolve one, the member is
    // recorded as Event-sourced instead of failing the whole registration.
    public static final String ENROL_SOURCE_EVENT          = 'Event';

    // ─── Enroll Method ────────────────────────────────────────────────────────
    // Per BG (2026-07-15): the payload's customer.enrolMethod is honoured only for
    // enrolSource = 'PMS - China'; every other channel records this default.
    public static final String ENROLL_METHOD_DEFAULT = 'Email';

    // ─── Exception ───────────────────────────────────────────────────────────

    public class LoyaltyProgramMemberConstantsException extends Exception {}
}
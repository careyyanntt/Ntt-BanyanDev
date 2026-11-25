/**
 * Static string constants for the Voucher object.
 * Centralises all picklist values, cancellation reasons, and other
 * magic strings so services and handlers never use inline literals.
 *
 * This service can be called by:
 * - VoucherExpirationBatch
 * - VoucherController
 * - VoucherSelector
 * - ReservationService
 *
 * Key Features:
 * - Voucher Status picklist values
 * - CancellationReason__c values
 *
 * @group Voucher
 * @see VoucherSelector
 * @see VoucherExpirationBatch
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-06-25: DigitalAlchemy
 * Added VOUCHER_DEF_NAME constants for VIPA and VIPB VoucherDefinition lookup.
 *
 * 2026-08-20: DigitalAlchemy
 * Fixed VISA CSV upload cap counters always showing 0 issued / full remaining
 * slots in bg-prod and bg-full: VOUCHER_DEF_NAME_VIPA/VIPB matched neither org's
 * live VoucherDefinition.Name after both records were renamed via Setup UI on
 * 2026-08-03 (VoucherDefinition is org data, not a deployable metadata component,
 * so the rename left no trace for retrieve/deploy to catch — bg-partial's records
 * were never touched and still matched the old names). Replaced the two Name
 * constants with VOUCHER_DEF_CODE_PREFIX_VIPA/VIPB: CodePrefix is baked into every
 * issued Voucher.VoucherCode and is identical across bg-partial/bg-full/bg-prod
 * today, unlike the admin-editable display Name.
 *
 */
public with sharing class VoucherConstants {

    // ─── Public API ──────────────────────────────────────────────────────────

    public static final String STATUS_ISSUED    = 'Issued';
    public static final String STATUS_RESERVED  = 'Reserved';
    public static final String STATUS_REDEEMED  = 'Redeemed';
    public static final String STATUS_EXPIRED   = 'Expired';
    public static final String STATUS_CANCELLED = 'Cancelled';

    public static final String CANCELLATION_REASON_RESERVATION_CANCELLED = 'Reservation cancelled';

    // ─── Visa VoucherDefinition Lookup ────────────────────────────────────────
    // CodePrefix, not Name: Name is a freely admin-editable display label (see
    // 2026-08-20 history note above) while CodePrefix is stamped into every
    // generated Voucher.VoucherCode and has stayed identical across every org.

    public static final String VOUCHER_DEF_CODE_PREFIX_VIPA = 'VISA-AP-SM-';
    public static final String VOUCHER_DEF_CODE_PREFIX_VIPB = 'VISA-AP-FT-';
}
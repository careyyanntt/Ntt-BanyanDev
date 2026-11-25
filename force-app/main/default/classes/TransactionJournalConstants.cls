/**
 * Static string constants for the TransactionJournal object.
 * Centralises the Status value and the JournalType / JournalSubType names that the
 * stay-accrual logic looks up by name, so handlers and selectors never use inline literals.
 *
 * This service can be called by:
 * - ReservationTriggerHandler
 * - TransactionJournalSelector
 *
 * Key Features:
 * - TransactionJournal Status value used on creation
 * - JournalType and JournalSubType names for stay accrual events
 *
 * @group Loyalty
 * @see TransactionJournalSelector
 * @see ReservationTriggerHandler
 *
 * History:
 * 2026-09-11: DigitalAlchemy
 * Initial version.
 *
 */
public with sharing class TransactionJournalConstants {

    // ─── Public API ──────────────────────────────────────────────────────────

    public static final String STATUS_PENDING = 'Pending';

    public static final String JOURNAL_TYPE_ACCRUAL = 'Accrual';

    // JournalSubType records must exist with exactly these names under the Accrual
    // JournalType in every org; the handler skips TJ creation when either is missing.
    public static final String SUBTYPE_CHECKED_IN  = 'Checked In';
    public static final String SUBTYPE_CHECKED_OUT = 'Checked Out';
}
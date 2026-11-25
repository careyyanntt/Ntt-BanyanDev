/**
 * One-off backfill batch that links legacy Reservation__c records to their
 * ReservationMasterData__c room-type record via RoomType__c, using
 * HotelId__c/PMSHotelId__c + Room_Type__c to derive the master-data external key.
 *
 * Proactive companion to the reactive dangling-lookup fix in
 * EnrollmentUtils.clearDanglingReservationMasterDataLookups: that fix only clears
 * a broken RoomType__c reference when a guest's own reservations happen to be
 * reparented, leaving RoomType__c null afterward. This batch is what actually
 * re-links those (and any other historically-unlinked) reservations to current,
 * valid master data, instead of leaving them permanently blank.
 *
 * without sharing: this is an org-wide data-repair pass over Reservation__c,
 * not a user-facing operation — running with sharing enforced would silently
 * skip records outside the running user's visibility and leave the backfill
 * incomplete with no error signal.
 *
 * Key Features:
 * - Bulkified master-data lookup (single SOQL per chunk, no per-record queries)
 * - PMS Hotel Id remapping for the properties whose PMS id differs from HotelId__c
 * - ReservationTriggerHandler is bypassed for the backfill DML: this is a
 *   data-repair-only update, so Reservation trigger side effects (status
 *   recalculation, post-stay survey URL stamping, transaction journal creation)
 *   are irrelevant here and were adding unnecessary SOQL/log volume per chunk
 *
 * @group Reservation
 * @see ReservationSelector
 * @see EnrollmentUtils
 *
 * History:
 * 2026-08-17: DigitalAlchemy
 * Bypass ReservationTriggerHandler around the backfill DML and route the update
 * through DatabaseUtils per house DML standard, to cut per-chunk SOQL/log volume
 * and remove the risk of unrelated Reservation automation firing during the
 * mass update (Weber reported excessive logs/slow batch execution).
 * 2026-08-17: DigitalAlchemy
 * Routed the ReservationMasterData__c lookup through the existing
 * ReservationSelector.selectReservationMasterdataByKey instead of inline SOQL,
 * per house convention (all queries for an object go through its selector).
 * Clubbed into bugfix-016 alongside the EnrollmentUtils dangling-lookup fix,
 * confirmed with Weber as remediation for the same underlying issue.
 *
 */
public without sharing class BackfillReservationRoomTypeBatch
    implements Database.Batchable<SObject> {

    private static final Map<String, String> PMS_HOTEL_ID_MAPPING =
        new Map<String, String>{
            'HB850' => 'BTSAAU',
            'HC283' => 'BTAEDB',
            'HB4T9' => 'BTQADH'
        };

    // ─── Public API ──────────────────────────────────────────────────────────

    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator([
            SELECT Id, HotelId__c, PMSHotelId__c, Room_Type__c
            FROM Reservation__c
            WHERE Room_Type__c != null
              AND (HotelId__c != null OR PMSHotelId__c != null)
              AND RoomType__c = null
        ]);
    }

    public void execute(
        Database.BatchableContext context,
        List<Reservation__c> scope
    ) {
        Set<String> externalKeys = new Set<String>();

        for (Reservation__c reservation : scope) {
            externalKeys.add(buildRoomTypeExternalKey(reservation));
        }

        Map<String, Id> roomTypeIdByExternalKey = new Map<String, Id>();

        for (ReservationMasterData__c masterData :
            ReservationSelector.selectReservationMasterdataByKey(externalKeys)
        ) {
            roomTypeIdByExternalKey.put(
                masterData.ExternalKey__c,
                masterData.Id
            );
        }

        List<Reservation__c> recordsToUpdate = new List<Reservation__c>();

        for (Reservation__c reservation : scope) {
            String externalKey = buildRoomTypeExternalKey(reservation);
            Id roomTypeId = roomTypeIdByExternalKey.get(externalKey);

            if (roomTypeId != null) {
                recordsToUpdate.add(new Reservation__c(
                    Id = reservation.Id,
                    RoomType__c = roomTypeId
                ));
            }
        }

        if (!recordsToUpdate.isEmpty()) {
            // Bypass ReservationTriggerHandler: this update only touches the
            // RoomType__c lookup, so status recalculation, post-stay survey URL
            // stamping, and transaction journal creation are all irrelevant and
            // were adding unnecessary SOQL/log volume to every chunk.
            TriggerHandler.bypass('ReservationTriggerHandler');
            try {
                DatabaseUtils.updateSObjects(recordsToUpdate, false);
            } finally {
                TriggerHandler.clearBypass('ReservationTriggerHandler');
            }
        }
    }

    public void finish(Database.BatchableContext context) {
        // Optional: send a completion notification or create an audit record.
    }

    // ─── Private Helpers ─────────────────────────────────────────────────────

    @TestVisible
    private static String buildRoomTypeExternalKey(
        Reservation__c reservation
    ) {
        String hotelId;

        // HotelId__c has higher priority when both fields contain a value.
        if (String.isNotBlank(reservation.HotelId__c)) {
            hotelId = reservation.HotelId__c.trim();
        } else {
            String pmsHotelId = reservation.PMSHotelId__c.trim();

            // Convert only the specified PMS Hotel Id values.
            hotelId = PMS_HOTEL_ID_MAPPING.containsKey(pmsHotelId)
                ? PMS_HOTEL_ID_MAPPING.get(pmsHotelId)
                : pmsHotelId;
        }

        return 'RoomType_' + hotelId + '_' + reservation.Room_Type__c.trim();
    }
}
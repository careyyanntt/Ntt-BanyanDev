@IsTest
private class BackfillReservationRoomTypeBatchTest {

    @testSetup
    static void createTestData() {
        List<Property__c> properties = new List<Property__c>{
            new Property__c(Hotel_Id__c = 'HOTEL001', PMSHotelId__c = 'TESTPMS001'),
            new Property__c(Hotel_Id__c = 'HOTEL003', PMSHotelId__c = 'TESTPMS003')
        };
        insert properties;

        List<ReservationMasterData__c> roomTypeMasters =
            new List<ReservationMasterData__c>{
                new ReservationMasterData__c(
                    ExternalKey__c = 'RoomType_HOTEL001_Deluxe',
                    FieldName__c = 'RoomType'
                ),
                new ReservationMasterData__c(
                    ExternalKey__c = 'RoomType_BTSAAU_Suite',
                    FieldName__c = 'RoomType'
                ),
                new ReservationMasterData__c(
                    ExternalKey__c = 'RoomType_HOTEL003_Premium',
                    FieldName__c = 'RoomType'
                )
            };
        insert roomTypeMasters;

        List<Reservation__c> reservations = new List<Reservation__c>{
            // HotelId__c is populated by Property__r.Hotel_Id__c.
            new Reservation__c(
                combinedKey__c = 'BackfillRoomTypeTest-1',
                Property__c = properties[0].Id,
                Room_Type__c = 'Deluxe'
            ),

            // HotelId__c is null; PMSHotelId__c HB850 must convert to BTSAAU.
            new Reservation__c(
                combinedKey__c = 'BackfillRoomTypeTest-2',
                PMSHotelId__c = 'HB850',
                Room_Type__c = 'Suite'
            ),

            // HotelId__c takes priority over PMSHotelId__c when both have values.
            new Reservation__c(
                combinedKey__c = 'BackfillRoomTypeTest-3',
                Property__c = properties[1].Id,
                PMSHotelId__c = 'HB850',
                Room_Type__c = 'Premium'
            ),

            // HC283 converts to BTAEDB, but no corresponding master data exists.
            new Reservation__c(
                combinedKey__c = 'BackfillRoomTypeTest-4',
                PMSHotelId__c = 'HC283',
                Room_Type__c = 'Unmatched'
            )
        };
        insert reservations;
    }

    @IsTest
    static void backfillRoomType_handlesHotelAndPmsHotelIds() {
        Map<String, Id> expectedMasterIdsByExternalKey =
            new Map<String, Id>();

        for (ReservationMasterData__c masterData : [
            SELECT Id, ExternalKey__c
            FROM ReservationMasterData__c
        ]) {
            expectedMasterIdsByExternalKey.put(
                masterData.ExternalKey__c,
                masterData.Id
            );
        }

        Test.startTest();
        Database.executeBatch(new BackfillReservationRoomTypeBatch(), 200);
        Test.stopTest();

        Map<String, Reservation__c> reservationsByRoomType =
            new Map<String, Reservation__c>();

        for (Reservation__c reservation : [
            SELECT Id, HotelId__c, PMSHotelId__c, Room_Type__c, RoomType__c
            FROM Reservation__c
            WHERE Room_Type__c IN ('Deluxe', 'Suite', 'Premium', 'Unmatched')
        ]) {
            reservationsByRoomType.put(
                reservation.Room_Type__c,
                reservation
            );
        }

        Assert.areEqual(
            expectedMasterIdsByExternalKey.get('RoomType_HOTEL001_Deluxe'),
            reservationsByRoomType.get('Deluxe').RoomType__c,
            'HotelId__c should be used when it is available.'
        );

        Assert.areEqual(
            expectedMasterIdsByExternalKey.get('RoomType_BTSAAU_Suite'),
            reservationsByRoomType.get('Suite').RoomType__c,
            'HB850 must be converted to BTSAAU when HotelId__c is blank.'
        );

        Assert.areEqual(
            expectedMasterIdsByExternalKey.get('RoomType_HOTEL003_Premium'),
            reservationsByRoomType.get('Premium').RoomType__c,
            'HotelId__c must take priority over PMSHotelId__c.'
        );

        Assert.isNull(
            reservationsByRoomType.get('Unmatched').RoomType__c,
            'Reservations without a matching master-data key must remain unlinked.'
        );
    }

    @IsTest
    static void buildRoomTypeExternalKey_handlesRemainingPmsRules() {
        Assert.areEqual(
            'RoomType_BTAEDB_Deluxe',
            BackfillReservationRoomTypeBatch.buildRoomTypeExternalKey(
                new Reservation__c(
                    PMSHotelId__c = 'HC283',
                    Room_Type__c = 'Deluxe'
                )
            ),
            'HC283 must convert to BTAEDB.'
        );

        Assert.areEqual(
            'RoomType_BTQADH_Deluxe',
            BackfillReservationRoomTypeBatch.buildRoomTypeExternalKey(
                new Reservation__c(
                    PMSHotelId__c = 'HB4T9',
                    Room_Type__c = 'Deluxe'
                )
            ),
            'HB4T9 must convert to BTQADH.'
        );

        Assert.areEqual(
            'RoomType_PMS001_Deluxe',
            BackfillReservationRoomTypeBatch.buildRoomTypeExternalKey(
                new Reservation__c(
                    PMSHotelId__c = 'PMS001',
                    Room_Type__c = 'Deluxe'
                )
            ),
            'An unmapped PMS Hotel Id must be used without conversion.'
        );
    }
}
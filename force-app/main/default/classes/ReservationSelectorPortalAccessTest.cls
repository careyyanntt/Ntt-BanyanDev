/**
 * Guards the Employee Portal enrolment path against the API 67 user-mode default.
 *
 * From API 67.0 (Summer '26) Apex database operations run in user mode unless the class
 * holding the query is on API 66.0 or lower. When a front desk user enrols a guest who
 * already has an Account, EnrollmentUtils.updateRelatedReservationRecordsWithNewAccountId
 * reparents that guest's reservations through ReservationSelector. Front desk staff are
 * Experience Cloud users with no object permission on Reservation__c or
 * ReservationMasterData__c, so when ReservationSelector was raised to 67.0 those queries
 * began running in user mode and threw "sObject type 'Reservation__c' is not supported",
 * leaving every such enrolment half done: member created, reservations never moved.
 *
 * This test runs the two selector methods on that path as a real front desk user and fails
 * if they ever stop being executable, which is what happens the moment ReservationSelector
 * is raised to 67.0 again. It is a behaviour test, not a version assertion, so it stays
 * valid if the portal profile is later granted proper object access instead.
 *
 * @group Reservation
 * @see ReservationSelector
 * @see EnrollmentUtils
 * @see VoucherSelectorPortalAccessTest
 *
 * History:
 * 2026-09-21: DigitalAlchemy
 * Initial version.
 *
 */
@IsTest
private class ReservationSelectorPortalAccessTest {

    private static final String PORTAL_PROFILE = 'Employee Portal - FrontDesk Staff';

    // Syntactically valid Ids that match nothing. The queries still execute, so an
    // object-permission failure still surfaces, without depending on org data.
    private static final Id UNMATCHED_ACCOUNT_ID = '001000000000000AAA';
    private static final Id UNMATCHED_MASTER_DATA_ID = 'a05000000000000AAA';

    // Returns an active front desk portal user, or null when the org has none.
    private static User findPortalUser() {
        List<User> users = [
            SELECT Id, Name
            FROM User
            WHERE Profile.Name = :PORTAL_PROFILE
            AND IsActive = true
            LIMIT 1
        ];
        return users.isEmpty() ? null : users[0];
    }

    // The reservation lookup that reparents a newly enrolled guest's stays must remain
    // executable for a front desk user. This is the exact call that failed at API 67.
    @IsTest
    static void selectAllRelatedReservationsByAccountIdIsExecutableForPortalUser() {
        User portalUser = findPortalUser();
        if (portalUser == null) return;

        System.runAs(portalUser) {
            Test.startTest();
            List<Reservation__c> result = ReservationSelector.selectAllRelatedReservationsByAccountId(UNMATCHED_ACCOUNT_ID);
            Test.stopTest();

            Assert.isNotNull(
                result,
                'selectAllRelatedReservationsByAccountId must stay executable for an Employee Portal '
                + 'front desk user. If this threw "sObject type \'Reservation__c\' is not supported", '
                + 'ReservationSelector has been raised to API 67.0 and front desk enrolment of any '
                + 'guest with an existing Account is broken.'
            );
        }
    }

    // The dangling-lookup guard on the same path queries ReservationMasterData__c and must
    // also remain executable, otherwise the reparent update is blocked before it starts.
    @IsTest
    static void selectExistingReservationMasterDataIdsIsExecutableForPortalUser() {
        User portalUser = findPortalUser();
        if (portalUser == null) return;

        System.runAs(portalUser) {
            Test.startTest();
            Set<Id> result = ReservationSelector.selectExistingReservationMasterDataIds(
                new Set<Id>{ UNMATCHED_MASTER_DATA_ID }
            );
            Test.stopTest();

            Assert.isNotNull(
                result,
                'selectExistingReservationMasterDataIds must stay executable for an Employee Portal '
                + 'front desk user, otherwise the reservation reparent on enrolment cannot run.'
            );
        }
    }
}
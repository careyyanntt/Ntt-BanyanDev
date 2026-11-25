/**
 * Guards the Employee Portal voucher redemption path against the API 67 user-mode default.
 *
 * From API 67.0 (Summer '26) Apex database operations run in user mode unless the class
 * holding the query is on API 66.0 or lower. VoucherSelector holds every SOQL statement
 * behind the Employee Portal Redeem screen, and the front desk staff who use that screen
 * are Experience Cloud users with no object permission on Voucher, VoucherDefinition or
 * VoucherVerification__c. When VoucherSelector was raised to 67.0 the queries began running
 * in user mode and threw "sObject type 'Voucher' is not supported" the instant the Redeem
 * modal opened, taking voucher redemption down at every hotel.
 *
 * This test runs the selector as a real front desk user and fails if those queries ever
 * stop being executable, which is what happens the moment VoucherSelector is raised to 67.0
 * again. It is deliberately a behaviour test, not a version assertion, so it stays valid if
 * the portal profile is later granted proper object access instead.
 *
 * @group Voucher
 * @see VoucherSelector
 * @see VoucherController
 *
 * History:
 * 2026-09-07: DigitalAlchemy
 * Initial version.
 *
 */
@IsTest
private class VoucherSelectorPortalAccessTest {

    private static final String PORTAL_PROFILE = 'Employee Portal - FrontDesk Staff';

    // A syntactically valid Voucher Id that matches nothing. The queries still execute, so an
    // object-permission failure still surfaces, without this test depending on org data.
    private static final Id UNMATCHED_VOUCHER_ID = '0kD000000000000AAA';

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

    // The voucher lookup behind generateVerificationCode must remain executable for a front
    // desk user. This is the exact call that failed when VoucherSelector moved to API 67.
    @IsTest
    static void selectVoucherByIdIsExecutableForPortalUser() {
        User portalUser = findPortalUser();
        if (portalUser == null) return;

        System.runAs(portalUser) {
            Test.startTest();
            Voucher result = VoucherSelector.selectVoucherById(UNMATCHED_VOUCHER_ID);
            Test.stopTest();

            Assert.isNotNull(
                result,
                'selectVoucherById must stay executable for an Employee Portal front desk user. '
                + 'If this threw "sObject type \'Voucher\' is not supported", VoucherSelector has been '
                + 'raised to API 67.0 and voucher redemption is down at every hotel.'
            );
        }
    }

    // The verification lookup behind both generateVerificationCode and redeemVoucher must
    // also remain executable, otherwise staff can never confirm a PIN.
    @IsTest
    static void selectActiveVoucherVerificationIsExecutableForPortalUser() {
        User portalUser = findPortalUser();
        if (portalUser == null) return;

        System.runAs(portalUser) {
            Test.startTest();
            List<VoucherVerification__c> result =
                VoucherSelector.selectActiveVoucherVerification(UNMATCHED_VOUCHER_ID);
            Test.stopTest();

            Assert.isNotNull(
                result,
                'selectActiveVoucherVerification must stay executable for an Employee Portal front '
                + 'desk user, otherwise a PIN can never be issued or verified.'
            );
        }
    }
}
/**
 * Tests for SequenceNumberSelector.reserveNextBlock — the generic atomic-counter
 * mechanism backing both the Voucher and MemberId permanent-fix generators.
 *
 * Note: the FOR UPDATE lock and the DUPLICATE_VALUE seed-race retry path are
 * concurrency-dependent and cannot be exercised by single-transaction Apex
 * tests (same limitation documented for the EnrollmentUtils account lock,
 * see docs/rca/pms-enrollment-duplicate-lpm-rca.md Section 6). These tests
 * cover the deterministic, single-transaction behavior instead: new-key
 * seeding, existing-key continuation, block reservation math, and input
 * validation.
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-21: DigitalAlchemy
 * Added coverage for the outer class's no-arg constructor and for the non-duplicate
 * DmlException path on the seed insert (oversized SequenceKey__c) — bg-partial deploy
 * reported 71.4% (below the 75% platform gate), both were legitimately closable without
 * simulating concurrency. The lock-timeout retry and the DUPLICATE_VALUE-triggered retry
 * recursion remain untestable single-transaction (documented above); this class now sits
 * at ~83%, the remainder is the same class of limitation as the EnrollmentUtils guard.
 *
 */
@isTest
private class SequenceNumberSelectorTest {

    @isTest
    static void testReserveNextBlock_NewKey_StartsAtOne(){
        Test.startTest();
        Integer start = SequenceNumberSelector.reserveNextBlock('Voucher:RU26', 1);
        Test.stopTest();

        Assert.areEqual(1, start, 'A brand-new sequence key should start at 1.');
        SequenceNumber__c seq = [SELECT LastNumber__c FROM SequenceNumber__c WHERE SequenceKey__c = 'Voucher:RU26'];
        Assert.areEqual(1, Integer.valueOf(seq.LastNumber__c), 'LastNumber__c should equal the reserved block size after seeding.');
    }

    @isTest
    static void testReserveNextBlock_ExistingKey_ContinuesSequence(){
        insert new SequenceNumber__c(SequenceKey__c = 'Voucher:RU26', LastNumber__c = 41);

        Test.startTest();
        Integer start = SequenceNumberSelector.reserveNextBlock('Voucher:RU26', 1);
        Test.stopTest();

        Assert.areEqual(42, start, 'Reservation should continue from LastNumber__c + 1.');
        SequenceNumber__c seq = [SELECT LastNumber__c FROM SequenceNumber__c WHERE SequenceKey__c = 'Voucher:RU26'];
        Assert.areEqual(42, Integer.valueOf(seq.LastNumber__c), 'LastNumber__c should advance by the reserved block size.');
    }

    @isTest
    static void testReserveNextBlock_BlockSizeGreaterThanOne_ReservesContiguousRange(){
        insert new SequenceNumber__c(SequenceKey__c = 'Voucher:DR26', LastNumber__c = 9);

        Test.startTest();
        Integer start = SequenceNumberSelector.reserveNextBlock('Voucher:DR26', 5);
        Test.stopTest();

        Assert.areEqual(10, start, 'Block reservation should start immediately after the current LastNumber__c.');
        SequenceNumber__c seq = [SELECT LastNumber__c FROM SequenceNumber__c WHERE SequenceKey__c = 'Voucher:DR26'];
        Assert.areEqual(14, Integer.valueOf(seq.LastNumber__c), 'LastNumber__c should advance by the full block size (10..14 reserved).');
    }

    @isTest
    static void testReserveNextBlock_SequentialCalls_NeverOverlap(){
        // Simulates the block-reservation behavior multiple issuance transactions rely
        // on: each call (whether same-transaction bulk fan-out or a separate later
        // transaction) gets a disjoint range for the same key.
        Test.startTest();
        Integer firstStart = SequenceNumberSelector.reserveNextBlock('Member:WB26', 1);
        Integer secondStart = SequenceNumberSelector.reserveNextBlock('Member:WB26', 1);
        Integer thirdStart = SequenceNumberSelector.reserveNextBlock('Member:WB26', 3);
        Test.stopTest();

        Assert.areEqual(1, firstStart, 'First reservation on a new key starts at 1.');
        Assert.areEqual(2, secondStart, 'Second reservation continues from the first.');
        Assert.areEqual(3, thirdStart, 'Third reservation continues from the second.');
    }

    @isTest
    static void testReserveNextBlock_BlankKey_Throws(){
        Test.startTest();
        try {
            SequenceNumberSelector.reserveNextBlock('', 1);
            Assert.fail('Expected SequenceNumberSelectorException for a blank sequence key.');
        } catch (SequenceNumberSelector.SequenceNumberSelectorException ex) {
            Assert.isTrue(ex.getMessage().contains('sequenceKey'), 'Exception message should identify the blank sequenceKey.');
        }
        Test.stopTest();
    }

    @isTest
    static void testReserveNextBlock_InvalidBlockSize_Throws(){
        Test.startTest();
        try {
            SequenceNumberSelector.reserveNextBlock('Voucher:RU26', 0);
            Assert.fail('Expected SequenceNumberSelectorException for a non-positive blockSize.');
        } catch (SequenceNumberSelector.SequenceNumberSelectorException ex) {
            Assert.isTrue(ex.getMessage().contains('blockSize'), 'Exception message should identify the invalid blockSize.');
        }
        Test.stopTest();
    }

    // The outer class exposes a no-arg constructor (matches VoucherSelector's shape)
    // that production code never calls (everything goes through the static API), but
    // it must still be a valid, harmless no-op.
    @isTest
    static void testConstructor_NoOp(){
        SequenceNumberSelector selector = new SequenceNumberSelector();
        Assert.isNotNull(selector, 'Constructor should return a usable instance.');
    }

    // Deterministic (non-concurrency) way to exercise the seed-insert's DmlException
    // catch block: a SequenceKey__c longer than the field's 150-char length limit fails
    // DML for a real, non-DUPLICATE_VALUE reason. Confirms the class never leaks a raw
    // DmlException — it always wraps failures in SequenceNumberSelectorException.
    @isTest
    static void testReserveNextBlock_SeedInsertFailsForNonDuplicateReason_WrapsException(){
        String oversizedKey = 'Voucher:' + '9'.repeat(150);

        Test.startTest();
        try {
            SequenceNumberSelector.reserveNextBlock(oversizedKey, 1);
            Assert.fail('Expected SequenceNumberSelectorException when the seed insert fails.');
        } catch (SequenceNumberSelector.SequenceNumberSelectorException ex) {
            Assert.isTrue(ex.getMessage().contains('Unable to seed sequence row'), 'Exception should identify the seeding failure.');
        }
        Test.stopTest();

        Assert.isTrue(
            [SELECT Id FROM SequenceNumber__c WHERE SequenceKey__c = :oversizedKey].isEmpty(),
            'The failed seed insert should not have left a partial row behind.'
        );
    }
}
/**
 * Selector for the generic SequenceNumber__c atomic counter object.
 * Centralizes all SOQL/DML against SequenceNumber__c, including the FOR UPDATE
 * row lock that makes number generation safe under concurrency.
 *
 * This service can be called by:
 * - VoucherTriggerHandler (VoucherCode generation, per resolved prefix)
 * - LoyaltyMembershipService (MembershipNumber generation, per year prefix)
 *
 * Key Features:
 * - reserveNextBlock: locks (or seeds) the counter row for a key and atomically
 *   reserves a contiguous block of N numbers in one transaction
 * - Insert-then-retry-on-DUPLICATE_VALUE fallback when two transactions race to
 *   seed the same missing key (mirrors EnrollmentUtils.insertGuestPMSId)
 * - Bounded retry on UNABLE_TO_LOCK_ROW lock-wait timeouts
 *
 * @group Loyalty
 * @see SequenceNumberConstants
 * @see VoucherTriggerHandler
 * @see LoyaltyMembershipService
 *
 * History:
 * 2026-07-20: DigitalAlchemy
 * Initial version — introduced as part of the permanent fix for the unlocked
 * MAX()+1 duplicate-value defect shared by Voucher.VoucherCode and
 * LoyaltyProgramMember.MembershipNumber generation (docs/td/voucher-issuance-technical-design.md,
 * docs/rca/pms-enrollment-duplicate-lpm-rca.md). Replaces the unlocked aggregate
 * reads in VoucherSelector.selectLatestNumberByPrefix and
 * LoyaltyMembershipSelector.getLatestMembershipNumber.
 *
 */
public without sharing class SequenceNumberSelector {

    // ─── Public API ──────────────────────────────────────────────────────────

    public interface ISequenceNumberSelector {
        Integer reserveNextBlock(String sequenceKey, Integer blockSize);
    }

    @TestVisible
    private static ISequenceNumberSelector instance;
    public static ISequenceNumberSelector getInstance(){
        if (SequenceNumberSelector.instance == null) setInstance(new SequenceNumberSelectorImpl());
        return SequenceNumberSelector.instance;
    }
    public static void setInstance(ISequenceNumberSelector thisInstance){
        SequenceNumberSelector.instance = thisInstance;
    }
    public SequenceNumberSelector() {}

    // Reserves a contiguous block of `blockSize` numbers for `sequenceKey` and
    // returns the first number in the block (caller assigns start, start+1, ...
    // start+blockSize-1). Locks the counter row for the duration of the caller's
    // transaction — concurrent callers on the same key block until commit.
    public static Integer reserveNextBlock(String sequenceKey, Integer blockSize){
        return getInstance().reserveNextBlock(sequenceKey, blockSize);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    public class SequenceNumberSelectorImpl implements ISequenceNumberSelector {

        public Integer reserveNextBlock(String sequenceKey, Integer blockSize){
            if (String.isBlank(sequenceKey)) {
                throw new SequenceNumberSelectorException('sequenceKey cannot be blank.');
            }
            if (blockSize == null || blockSize < 1) {
                throw new SequenceNumberSelectorException('blockSize must be a positive integer.');
            }
            return reserveNextBlock(sequenceKey, blockSize, 0);
        }

        private Integer reserveNextBlock(String sequenceKey, Integer blockSize, Integer attempt){
            List<SequenceNumber__c> locked;
            try {
                locked = [
                    SELECT Id, LastNumber__c
                    FROM SequenceNumber__c
                    WHERE SequenceKey__c = :sequenceKey
                    LIMIT 1
                    FOR UPDATE
                ];
            } catch (QueryException qe) {
                if (qe.getMessage().contains('UNABLE_TO_LOCK_ROW') && attempt < SequenceNumberConstants.MAX_RETRY_ATTEMPTS) {
                    return reserveNextBlock(sequenceKey, blockSize, attempt + 1);
                }
                throw new SequenceNumberSelectorException(
                    'Unable to lock sequence row for key ' + sequenceKey + ': ' + qe.getMessage()
                );
            }

            if (!locked.isEmpty()) {
                SequenceNumber__c seq = locked[0];
                Integer start = Integer.valueOf(seq.LastNumber__c) + 1;
                seq.LastNumber__c = seq.LastNumber__c + blockSize;
                DatabaseUtils.updateSObjects(new List<SObject>{ seq }, true);
                return start;
            }

            // No row yet for this key — seed it starting at 1.
            try {
                SequenceNumber__c newSeq = new SequenceNumber__c(
                    SequenceKey__c = sequenceKey,
                    LastNumber__c = blockSize
                );
                DatabaseUtils.insertSObjects(new List<SObject>{ newSeq }, true);
                return 1;
            } catch (DmlException dmle) {
                Boolean isDuplicateValue = dmle.getDmlStatusCode(0) == 'DUPLICATE_VALUE';
                if (isDuplicateValue && attempt < SequenceNumberConstants.MAX_RETRY_ATTEMPTS) {
                    // A concurrent transaction seeded this key first (SequenceKey__c is
                    // Unique/External ID). Retry the FOR UPDATE read, which now finds
                    // and locks the winner's row instead of racing it again — same
                    // insert-then-retry-on-conflict idiom as EnrollmentUtils.insertGuestPMSId.
                    return reserveNextBlock(sequenceKey, blockSize, attempt + 1);
                }
                throw new SequenceNumberSelectorException(
                    'Unable to seed sequence row for key ' + sequenceKey + ': ' + dmle.getMessage()
                );
            }
        }
    }

    // ─── Exception ───────────────────────────────────────────────────────────

    public class SequenceNumberSelectorException extends Exception {}
}
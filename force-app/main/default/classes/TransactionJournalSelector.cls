/**
 * Centralises all SOQL for the TransactionJournal object.
 * Implements the interface + getInstance/setInstance factory to support test mock injection.
 *
 * This service can be called by:
 * - ReservationTriggerHandler
 *
 * Key Features:
 * - Single source of truth for TransactionJournal SOQL
 * - Mock-injectable via ITransactionJournalSelector for unit tests
 *
 * @group Loyalty
 * @see TransactionJournalConstants
 *
 * History:
 * 2026-09-11: DigitalAlchemy
 * Initial version. selectByReservationIds backs the duplicate guard in
 * ReservationTriggerHandler.doCreateTransactionJournal.
 *
 */
public with sharing class TransactionJournalSelector {

    public interface ITransactionJournalSelector {
        List<TransactionJournal> selectByReservationIds(Set<Id> reservationIds);
    }

    @TestVisible
    private static ITransactionJournalSelector instance;
    public static ITransactionJournalSelector getInstance(){
        if(TransactionJournalSelector.instance == null) setInstance(new TransactionJournalSelectorImpl());
        return TransactionJournalSelector.instance;
    }
    public static void setInstance(ITransactionJournalSelector thisInstance){
        TransactionJournalSelector.instance = thisInstance;
    }
    public TransactionJournalSelector() {}

    // ─── Public API ──────────────────────────────────────────────────────────

    // Returns every TransactionJournal linked to the given reservations, with its sub type name.
    public static List<TransactionJournal> selectByReservationIds(Set<Id> reservationIds){
        return getInstance().selectByReservationIds(reservationIds);
    }

    // ─── Inner Classes ───────────────────────────────────────────────────────

    public class TransactionJournalSelectorImpl implements ITransactionJournalSelector {

        // Null/blank Ids are stripped first: 'WHERE Reservation__c IN (null)' would otherwise
        // match every TransactionJournal with an empty Reservation__c lookup org-wide.
        public List<TransactionJournal> selectByReservationIds(Set<Id> reservationIds){
            Set<Id> cleanIds = new Set<Id>();
            if(reservationIds != null){
                for(Id eachId : reservationIds){
                    if(eachId != null) cleanIds.add(eachId);
                }
            }
            if(cleanIds.isEmpty()) return new List<TransactionJournal>();
            return [SELECT Id,
                            Reservation__c,
                            MemberId,
                            JournalTypeId,
                            JournalSubTypeId,
                            JournalSubType.Name,
                            ActivityDate,
                            Status,
                            TransactionAmount
                    FROM TransactionJournal
                    WHERE Reservation__c IN :cleanIds];
        }
    }
}
/**
 * Service class for managing GuestPMSId__c records.
 * Handles upsert operations and PMS ID relationship management.
 */
public with sharing class AccountGuestPMSIdService {

    // ─── Constants ───────────────────────────────────────────────────────
    private static final String GUEST_PMS_ID_KEY_SUFFIX = '_GST';

    // ─── Public API ──────────────────────────────────────────────────────

    /**
     * Upserts a GuestPMSId record for an account
     * @param isGuest Whether this is a guest account (not a Banyan member)
     * @param accountId The account ID to associate with
     * @param existingPmsIds List of existing PMS IDs for this account
     * @param requestBody The request containing PMS ID data
     * @param withRollback Whether to rollback on duplicate errors (for new records)
     */
    public static void upsertGuestPMSId(
        Boolean isGuest, 
        Id accountId, 
        List<GuestPMSId__c> existingPmsIds, 
        AccountListener.AccountRequest requestBody, 
        Boolean withRollback
    ) {
        if (accountId == null || requestBody == null || 
            requestBody.customer == null || 
            requestBody.customer.Guest_Id_PMS__c == null) {
            return;
        }

        GuestPMSId__c thisPMSId = buildGuestPMSId(
            isGuest, 
            accountId, 
            existingPmsIds, 
            requestBody
        );

        Schema.SObjectField keyField = GuestPMSId__c.CombineId__c.getDescribe().getSObjectField();
        DatabaseUtils.SObjectDmlResults results = DatabaseUtils.upsertSObjects(
            new List<GuestPMSId__c>{thisPMSId}, 
            false, 
            keyField
        );

        if (!results.mapSObjectsFailureWithErrors.isEmpty() || Test.isRunningTest()) {
            List<GuestPMSId__c> retryablePmsIds = AccountDmlErrorHandler.processDmlErrors(
                results, 
                requestBody,
                GuestPMSId__c.getSObjectType(),
                withRollback
            );

            // Retry update for existing records with duplicates
            if (!retryablePmsIds.isEmpty() && !withRollback) {
                DatabaseUtils.updateSObjects(retryablePmsIds, false);
            }
        }
    }

    // ─── Private Helpers ─────────────────────────────────────────────────

    /**
     * Builds a GuestPMSId record from request data
     * @param isGuest Whether this is a guest account
     * @param accountId The account ID
     * @param existingPmsIds Existing PMS IDs for this account
     * @param requestBody The request data
     * @return Constructed GuestPMSId record
     */
    private static GuestPMSId__c buildGuestPMSId(
        Boolean isGuest, 
        Id accountId, 
        List<GuestPMSId__c> existingPmsIds, 
        AccountListener.AccountRequest requestBody
    ) {
        GuestPMSId__c thisPMSId = new GuestPMSId__c();
        String key = requestBody.customer.hotel_Id__pc + '_' + 
                     requestBody.customer.Guest_Id_PMS__c;
        String childId = isGuest ? key + GUEST_PMS_ID_KEY_SUFFIX : key;

        thisPMSId.Account__c = accountId;
        thisPMSId.ChildId__c = childId;
        thisPMSId.CombineId__c = key + childId;
        thisPMSId.UnifyId__c = key + childId;

        if (existingPmsIds == null || existingPmsIds.isEmpty()) {
            thisPMSId.isPrimary__c = true;
            thisPMSId.ParentId__c = key;
        } else {
            thisPMSId.isPrimary__c = false;
            thisPMSId.ParentId__c = existingPmsIds[0].ParentId__c;

            if (isGuest) {
                // For guest accounts, look for an existing record covering this hotelId+GuestPMSId
                // (with or without _GST). If found, stamp its Id so the upsert performs an UPDATE
                // instead of creating a duplicate with a different _GST-suffixed CombineId__c.
                for (GuestPMSId__c existing : existingPmsIds) {
                    if (existing.ChildId__c == key ||
                        existing.ChildId__c == key + GUEST_PMS_ID_KEY_SUFFIX) {
                        thisPMSId.Id = existing.Id;
                        thisPMSId.ChildId__c = existing.ChildId__c;
                        thisPMSId.CombineId__c = existing.CombineId__c;
                        thisPMSId.UnifyId__c = existing.UnifyId__c;
                        thisPMSId.isPrimary__c = existing.isPrimary__c;
                        thisPMSId.ParentId__c = existing.ParentId__c;
                        break;
                    }
                }
            }
        }

        return thisPMSId;
    }
}
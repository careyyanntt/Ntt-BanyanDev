/**
 * Test coverage for VisaBatchUploadLineItemTriggerHandler.
 * Exercises the before-insert normalization (CardholderType__c short-code aliases,
 * non-romanized name stripping) and the parent auto-creation / split-and-suffix
 * grouping, via direct DML inserts — simulating Data Loader / manual entry, which
 * bypass the visaBatchUploadCsv LWC's own client-side normalization entirely.
 *
 * @group VisaPartnership
 * @see VisaBatchUploadLineItemTriggerHandler
 * @see VisaBatchUploadLineItemTrigger
 *
 * History:
 * 2026-07-24: DigitalAlchemy
 * Initial version — added alongside CardholderType__c short-code aliases (VIPP/VI),
 * non-romanized name stripping, and the split-and-suffix consolidated-file upload.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: one BatchReference__c can now legitimately carry both
 * cardholder types (the CSV LWC no longer splits by type before chunking). Added
 * shouldCreateOneMixedParent_ForOneReferenceWithBothTypesInSameInsert (same-transaction
 * mix) and shouldFlipParentToMixed_WhenSecondChunkIntroducesNewType (cross-transaction
 * mix — the common case now that a file's chunks aren't grouped by type), plus
 * shouldNotFlipToMixed_WhenSecondChunkIsSameType as the negative case proving the flip
 * doesn't fire on a same-type second chunk.
 *
 */
@isTest
public class VisaBatchUploadLineItemTrgHandlerTest {

    // ─── Helpers ─────────────────────────────────────────────────────────────

    static VisaBatchUploadLineItem__c buildItem(String batchReference, String cardholderType,
                                                String firstName, String lastName, String email, Integer rowNumber) {
        return new VisaBatchUploadLineItem__c(
            BatchReference__c        = batchReference,
            FirstName__c             = firstName,
            LastName__c              = lastName,
            Email__c                 = email,
            CardholderType__c        = cardholderType,
            IsEligibleForCompStay__c = true,
            RowNumber__c             = rowNumber,
            Status__c                = VisaBatchUploadConstants.LINE_STATUS_PENDING
        );
    }

    // ─── Tests: CardholderType__c alias normalization ───────────────────────

    @isTest
    static void shouldNormalizeShortCodes_ToCanonicalPicklistValues() {
        Test.startTest();
        insert new List<VisaBatchUploadLineItem__c>{
            buildItem('TEST-ALIAS-001', 'VIPP', 'Jane', 'Doe', 'jane.alias@example.com', 1),
            buildItem('TEST-ALIAS-001', 'vi', 'John', 'Smith', 'john.alias@example.com', 2)
        };
        Test.stopTest();

        Map<String, String> typeByEmail = new Map<String, String>();
        for (VisaBatchUploadLineItem__c item : [
            SELECT Email__c, CardholderType__c FROM VisaBatchUploadLineItem__c WHERE BatchReference__c = 'TEST-ALIAS-001'
        ]) {
            typeByEmail.put(item.Email__c, item.CardholderType__c);
        }
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, typeByEmail.get('jane.alias@example.com'),
            '"VIPP" should normalize to the canonical VISA VIP A value');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_B, typeByEmail.get('john.alias@example.com'),
            'Lower-case "vi" should normalize to the canonical VISA VIP B value');
    }

    @isTest
    static void shouldLeaveLongFormValues_Unchanged() {
        Test.startTest();
        insert buildItem('TEST-ALIAS-002', VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            'Jane', 'Doe', 'jane.longform@example.com', 1);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT CardholderType__c FROM VisaBatchUploadLineItem__c WHERE Email__c = 'jane.longform@example.com'
        ];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, item.CardholderType__c,
            'Long-form values must keep working unchanged for old templates / Data Loader files');
    }

    // ─── Tests: non-romanized name stripping ────────────────────────────────

    @isTest
    static void shouldStripNonRomanizedCharacters_FromNames() {
        Test.startTest();
        insert buildItem('TEST-NAME-001', VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            '䢖guo', 'Smîth', 'name.strip@example.com', 1);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT FirstName__c, LastName__c FROM VisaBatchUploadLineItem__c WHERE Email__c = 'name.strip@example.com'
        ];
        Assert.areEqual('guo', item.FirstName__c, 'Non-romanized character should be stripped, leaving the Latin remainder');
        Assert.areEqual('Smîth', item.LastName__c, 'Accented Latin characters are allowed and must not be stripped');
    }

    @isTest
    static void shouldLeaveRomanizedNames_Unchanged() {
        Test.startTest();
        insert buildItem('TEST-NAME-002', VisaBatchUploadConstants.TYPE_VISA_VIP_A,
            'Mary-Jane', 'O\'Neil', 'name.plain@example.com', 1);
        Test.stopTest();

        VisaBatchUploadLineItem__c item = [
            SELECT FirstName__c, LastName__c FROM VisaBatchUploadLineItem__c WHERE Email__c = 'name.plain@example.com'
        ];
        Assert.areEqual('Mary-Jane', item.FirstName__c, 'Hyphenated Latin names must be left untouched');
        Assert.areEqual('O\'Neil', item.LastName__c, 'Apostrophes in Latin names must be left untouched');
    }

    // ─── Tests: split-and-suffix parent creation ────────────────────────────

    @isTest
    static void shouldCreateTwoTypedParents_ForTwoSuffixedBatchReferencesInOneInsert() {
        Test.startTest();
        insert new List<VisaBatchUploadLineItem__c>{
            buildItem('TEST-SPLIT-001-VIPP', 'VIPP', 'Jane', 'Doe', 'split.vipp@example.com', 1),
            buildItem('TEST-SPLIT-001-VI', 'VI', 'John', 'Smith', 'split.vi@example.com', 1)
        };
        Test.stopTest();

        Map<String, VisaBatchUpload__c> parentByRef = new Map<String, VisaBatchUpload__c>();
        for (VisaBatchUpload__c parent : [
            SELECT BatchReference__c, VoucherType__c
            FROM VisaBatchUpload__c
            WHERE BatchReference__c IN ('TEST-SPLIT-001-VIPP', 'TEST-SPLIT-001-VI')
        ]) {
            parentByRef.put(parent.BatchReference__c, parent);
        }

        Assert.areEqual(2, parentByRef.size(),
            'One combined insert carrying two distinct suffixed batch references should create two parents');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, parentByRef.get('TEST-SPLIT-001-VIPP').VoucherType__c,
            'The VIPP-suffixed parent should be typed VISA VIP A');
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_B, parentByRef.get('TEST-SPLIT-001-VI').VoucherType__c,
            'The VI-suffixed parent should be typed VISA VIP B');
    }

    // ─── Tests: single-record consolidation — Mixed detection (2026-07-29) ──

    @isTest
    static void shouldCreateOneMixedParent_ForOneReferenceWithBothTypesInSameInsert() {
        Test.startTest();
        insert new List<VisaBatchUploadLineItem__c>{
            buildItem('TEST-MIXED-001', VisaBatchUploadConstants.TYPE_VISA_VIP_A, 'Jane', 'Doe', 'mixed.same1@example.com', 1),
            buildItem('TEST-MIXED-001', VisaBatchUploadConstants.TYPE_VISA_VIP_B, 'John', 'Smith', 'mixed.same2@example.com', 2)
        };
        Test.stopTest();

        Assert.areEqual(2, [SELECT COUNT() FROM VisaBatchUploadLineItem__c WHERE BatchReference__c = 'TEST-MIXED-001'],
            'Both rows should land under the SAME reference/parent');
        VisaBatchUpload__c parent = [SELECT VoucherType__c FROM VisaBatchUpload__c WHERE BatchReference__c = 'TEST-MIXED-001'];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_MIXED, parent.VoucherType__c,
            'A reference carrying both types in one insert should be stamped Mixed');
    }

    @isTest
    static void shouldFlipParentToMixed_WhenSecondChunkIntroducesNewType() {
        // Common case now that the CSV LWC no longer groups rows by type before
        // chunking: chunk 1 creates a single-type parent, chunk 2 (a LATER, separate
        // transaction) introduces the second type under the same reference.
        insert buildItem('TEST-MIXED-002', VisaBatchUploadConstants.TYPE_VISA_VIP_A, 'Jane', 'Doe', 'mixed.cross1@example.com', 1);
        VisaBatchUpload__c beforeSecondChunk = [SELECT VoucherType__c FROM VisaBatchUpload__c WHERE BatchReference__c = 'TEST-MIXED-002'];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, beforeSecondChunk.VoucherType__c,
            'Parent should start out single-typed after the first chunk');

        Test.startTest();
        insert buildItem('TEST-MIXED-002', VisaBatchUploadConstants.TYPE_VISA_VIP_B, 'John', 'Smith', 'mixed.cross2@example.com', 2);
        Test.stopTest();

        VisaBatchUpload__c afterSecondChunk = [SELECT VoucherType__c FROM VisaBatchUpload__c WHERE BatchReference__c = 'TEST-MIXED-002'];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_MIXED, afterSecondChunk.VoucherType__c,
            'Parent should flip to Mixed once a later chunk introduces the second type');
    }

    @isTest
    static void shouldNotFlipToMixed_WhenSecondChunkIsSameType() {
        insert buildItem('TEST-MIXED-003', VisaBatchUploadConstants.TYPE_VISA_VIP_A, 'Jane', 'Doe', 'mixed.sametype1@example.com', 1);

        Test.startTest();
        insert buildItem('TEST-MIXED-003', VisaBatchUploadConstants.TYPE_VISA_VIP_A, 'John', 'Smith', 'mixed.sametype2@example.com', 2);
        Test.stopTest();

        VisaBatchUpload__c parent = [SELECT VoucherType__c FROM VisaBatchUpload__c WHERE BatchReference__c = 'TEST-MIXED-003'];
        Assert.areEqual(VisaBatchUploadConstants.TYPE_VISA_VIP_A, parent.VoucherType__c,
            'A second chunk of the SAME type must not flip the parent to Mixed');
    }
}
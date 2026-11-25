/**
 * Visa CSV direct-upload screen (TD §20.5, Option C — parse-and-discard).
 * Reads the VISA cardholder CSV entirely in browser memory (lightning-input
 * type="file" + FileReader — the file is never stored in Salesforce), parses and
 * validates it client-side, shows a preflight review (cap position, duplicate-file
 * and reference-in-use warnings), inserts rows via chunked Apex calls, then stamps
 * the audit trail (file name / row count / SHA-256 checksum) and auto-starts
 * VisaCardholderBatch through the shared guard-and-launch service when the
 * AutoProcessOnUpload__c kill switch is on.
 *
 * History:
 * 2026-07-08: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-08: DigitalAlchemy
 * Header-mapping failure fix: delimiter auto-detection (comma/semicolon/tab —
 * Excel locale exports), UTF-16 BOM decoding, header alias spellings, and the
 * missing-column error now lists the headers actually found in the file.
 *
 * 2026-07-08: DigitalAlchemy
 * Field-API-name headers supported (trailing __c stripped in normalization —
 * the BG template uses Email__c etc.); WithBanyanId__c and RowNumber__c columns
 * now mapped (file's own row numbers win over positional); unmapped columns
 * surface as an "ignored column(s)" warning instead of dropping silently.
 *
 * 2026-07-09: DigitalAlchemy
 * Duplicate file upgraded from warning to hard block per BG (clean data):
 * preflight match now errors on the select screen; saveRows carries
 * fileChecksum + uploadId so the server enforces the same rule.
 *
 * 2026-07-10: DigitalAlchemy
 * BG demo feedback: BatchReference is no longer read from the CSV — it is
 * auto-generated as "FILENAME-<YYYYMMDD>" (uppercase, .csv dropped, underscores/
 * spaces → hyphens, other specials removed, no double hyphens) and stamped on
 * every row. A BatchReference column in the file is ignored (surfaces in the
 * ignored-columns warning) so old templates still upload cleanly.
 *
 * 2026-07-13: DigitalAlchemy
 * BG demo feedback: IsEligibleForCompStay is now a required column and each row
 * must carry exactly Y or N (case-insensitive) — any other value (blank, true,
 * false, 1, 0) rejects the row into the parse-error list. Previously the column
 * was optional and truthy values were coerced, non-truthy silently became false.
 *
 * 2026-07-24: DigitalAlchemy
 * BG feedback, three changes:
 * - CardholderType accepts the short codes VIPP/VI (aliases for VISA VIP A / VISA
 *   VIP B) in addition to the long-form values — normalized client-side before
 *   validation so both old and new templates upload cleanly.
 * - Consolidated file upload (split-and-suffix): a single file may now mix both
 *   cardholder types. Rows are split into up to two groups, each uploaded under
 *   its own suffixed batch reference (<file>-<date>-VIPP / -VI) so the existing
 *   one-parent-per-BatchReference__c trigger logic creates two correctly-typed
 *   VisaBatchUpload__c records with no backend change. Since only one
 *   VisaCardholderBatch may run org-wide at a time, group 2's batch is only
 *   started after group 1's finishes (polled via getJobStatus); when both groups
 *   auto-start, each batch is launched with suppressAlert so sendCombinedAlerts
 *   can send one alert email per kind (cap, existing-member) instead of one per
 *   batch, once both complete.
 * - Non-romanized characters are stripped from FirstName/LastName as a precaution
 *   (e.g. "䢖guo" -> "guo"), rows affected surface as a single rollup warning.
 *
 * 2026-07-27: DigitalAlchemy
 * Fixed false-positive duplicate-file block found in BG UAT (2026-07-25): every
 * two-cardholder-type file failed because group 2's first saveRows chunk matched
 * group 1's own just-created sibling parent via the shared file checksum. saveRows
 * now receives excludeUploadIds (sibling group uploadIds already created this
 * session) so the server-side duplicate check skips them.
 *
 * Added repairMojibake: BG's sample file contained UTF-8 text re-saved as Latin-1
 * ("ZoÃ«" instead of "Zoë") — reinterpreting each name's char codes as raw bytes and
 * decoding those as UTF-8 recovers the original text. Runs BEFORE stripNonRomanized
 * so the corrupted second byte isn't dropped as if it were genuine non-Latin script;
 * no-op on any string that isn't Latin-1-shaped or doesn't decode to valid UTF-8, so
 * normal names are never altered. Rows affected surface as their own rollup warning,
 * separate from the non-romanized-stripping warning (repaired vs. removed).
 *
 * CardholderType now accepts ONLY the short codes (VIPP/VI) — the long-form values
 * are no longer valid file input (they still normalize fine everywhere else, since
 * VisaCardholderBatch/the trigger handler/Data Loader all key off the canonical
 * picklist values unchanged; this restriction is specific to what the LWC accepts
 * as a literal CSV cell value). normalizeCardholderType now returns null instead of
 * falling back to the raw value, since a literal "VISA VIP A" would otherwise
 * coincidentally equal the internal TYPE_VIPA constant and slip past validateRow.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation per further BG UAT feedback: two VisaBatchUpload__c
 * records (and two "View Record" buttons) for one file was exactly the scenario the
 * 2026-07-24 split-and-suffix design existed to avoid, but BG wants the single-record
 * UX instead. Removed the type-based split entirely — a mixed file now uploads under
 * ONE batchReference (no more -VIPP/-VI suffix) as a single row stream, in one
 * saveRows/finalizeUpload sequence, landing on ONE VisaBatchUpload__c record (the
 * trigger handler stamps VoucherType__c = 'Mixed' when both types are present). This
 * also removes the job-polling/wait-for-sibling-batch logic, the excludeUploadIds
 * sibling-dedup workaround, and the LWC-side combined-alert orchestration — all of it
 * existed only to choreograph two sequential sibling batches, and a single batch run
 * has none of those problems. getPreflight now takes every distinct cardholder type
 * detected in the file and returns one cap tile per type (capsByType) shown together
 * on the review screen; the done screen shows a single "View Batch Record" button.
 *
 * 2026-07-29: DigitalAlchemy
 * BG feedback: the consolidation removed the per-group "Rows" count the split-and-suffix
 * panels used to show. Re-added as a rowCount on each capTiles entry (counted client-side
 * from this.rows by cardholderType) so the review screen still shows how many VIPP/VI
 * rows are in the file, now alongside the shared record's capacity info instead of a
 * separate per-type record.
 *
 * 2026-08-03: DigitalAlchemy
 * BG UAT feedback: TYPE_VIPA/TYPE_VIPB now equal the short codes 'VIPP'/'VI' directly
 * (previously 'VISA VIP A'/'VISA VIP B', expanded from the short-code file input) —
 * CardholderType__c/VoucherType__c store the short form end-to-end, so the
 * now-redundant TYPE_LABELS lookup was removed.
 *
 */
import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getPreflight from '@salesforce/apex/VisaBatchUploadCsvController.getPreflight';
import saveRows from '@salesforce/apex/VisaBatchUploadCsvController.saveRows';
import finalizeUpload from '@salesforce/apex/VisaBatchUploadCsvController.finalizeUpload';
import getInFlightBatchProgress from '@salesforce/apex/VisaBatchUploadController.getInFlightBatchProgress';

// How often to re-check a running batch. Six seconds is frequent enough that the bar visibly
// moves on a long run, without hammering the server for the twenty-five minutes a large file
// can take. Polling stops the moment the batch clears or the component is destroyed.
const IN_FLIGHT_POLL_MS = 6000;

const ROWS_PER_CHUNK = 200;
const MAX_ERRORS_SHOWN = 10;
// Canonical short codes (2026-08-03, BG UAT feedback): CardholderType__c /
// VoucherType__c now store these directly — no more expansion to a long form, since
// the short codes are already what the file and the batch-reference suffixes use.
const TYPE_VIPA = 'VIPP';
const TYPE_VIPB = 'VI';
// Accepted CardholderType file values, normalized (lower-case, [a-z0-9] only) ->
// canonical. Per BG (2026-07-27): the CSV template accepts ONLY the short codes —
// long-form values are rejected by validateRow.
const CARDHOLDER_TYPE_ALIASES = {
    vipp: TYPE_VIPA,
    vi: TYPE_VIPB
};

// Normalized CSV header → row property. Normalization strips everything but [a-z0-9]
// so "First Name", "first_name" and "FirstName" all match; common alias spellings
// from typical VISA/Excel exports are included. BatchReference is deliberately NOT
// mapped (2026-07-10, per BG): it is auto-generated from the file name + today's
// date; any BatchReference column in the file is ignored (surfaced as a warning).
const HEADER_MAP = {
    firstname             : 'firstName',
    givenname             : 'firstName',
    lastname              : 'lastName',
    surname               : 'lastName',
    familyname            : 'lastName',
    email                 : 'email',
    emailaddress          : 'email',
    cardholderemail       : 'email',
    cardholdertype        : 'cardholderType',
    cardtype              : 'cardholderType',
    vouchertype           : 'cardholderType',
    viptype               : 'cardholderType',
    iseligibleforcompstay : 'eligibleForCompStay',
    eligibleforcompstay   : 'eligibleForCompStay',
    compstayeligible      : 'eligibleForCompStay',
    iseligibleforcompstays: 'eligibleForCompStay',
    withbanyanid          : 'withBanyanId',
    rownumber             : 'rowNumber'
};
// eligibleForCompStay required per BG (2026-07-13): the flag drives comp-night voucher
// issuance, so every row must carry an explicit Y or N — anything else errors the row.
const REQUIRED_HEADERS = ['email', 'cardholderType', 'eligibleForCompStay'];
const TRUTHY_FLAGS = ['y'];
// Allow-list for names (2026-07-24, precaution per BG): Latin letters, accented Latin
// (Latin-1 Supplement / Latin Extended-A), space, hyphen, apostrophe, period. Everything
// else (CJK, Cyrillic, etc.) is stripped, e.g. "䢖guo" -> "guo".
const NON_ROMANIZED_PATTERN = /[^A-Za-zÀ-ÿĀ-ſ' \-.]/g;

export default class VisaBatchUploadCsv extends NavigationMixin(LightningElement) {

    step = 'select';            // select | review | uploading | done
    fileName = '';
    fileChecksum = '';
    rowErrors = [];              // { rowNumber, reason }
    duplicateEmails = [];        // in-file duplicates, excluded from upload
    fileWarnings = [];           // file-level warnings (ignored columns, merge-into-existing, duplicate file)
    batchReference = '';         // <FILENAME>-<YYYYMMDD>, shared by every row regardless of type
    rows = [];                   // all valid parsed rows, in original file order (types may mix)
    capTiles = [];                // decorated preflight cap info, one entry per type present
    autoProcessEnabled = false;
    referenceInUse = false;
    savedCount = 0;
    uploadId = null;
    finalizeResult = null;
    uploadStageMessage = '';
    errorMessage = '';
    isParsing = false;

    // Progress of whatever VISA batch is already running org-wide, if any. Only one may run at
    // a time, so a running batch means this upload would be refused at the very end — after the
    // file has been parsed and saved. Checking up front turns that wasted effort into a wait
    // with a visible finish line.
    inFlightProgress = null;
    inFlightPollId = null;

    // ─── Lifecycle ───

    connectedCallback() {
        this.refreshInFlightProgress();
    }

    disconnectedCallback() {
        this.stopInFlightPolling();
    }

    // ─── In-flight batch guard ───

    get isBatchRunning() {
        return this.inFlightProgress?.isRunning === true;
    }

    // Blocks file selection while another batch runs. Without this the user parses a file,
    // waits through the upload, and only then learns it could not start.
    get isFileInputDisabled() {
        return this.isParsing || this.isBatchRunning;
    }

    get inFlightHeadline() {
        if (!this.isBatchRunning) return '';
        return this.inFlightProgress.isPreparing
            ? 'A Visa batch is starting up'
            : 'A Visa batch is already running';
    }

    // Counts only, no time estimate. Chunk durations vary too much to predict honestly, and a
    // wrong figure is worse than none because people plan around it.
    get inFlightDetail() {
        if (!this.isBatchRunning) return '';
        const p = this.inFlightProgress;
        if (p.isPreparing) {
            return 'It is still working out how much there is to do. Progress will appear shortly.';
        }
        return `${p.itemsProcessed} of ${p.totalItems} batches processed (${p.percentComplete}%). `
            + 'Only one Visa batch can run at a time, so please wait for this one to finish.';
    }

    get inFlightPercent() {
        return this.inFlightProgress?.percentComplete ?? 0;
    }

    // Holds the next upload back until the current batch clears. Showing the reason on the
    // done screen, next to a disabled button, is more honest than an enabled button that
    // leads to a refusal — the user learns the constraint before acting on it, not after.
    get isUploadAnotherDisabled() {
        return this.isBatchRunning;
    }

    get uploadAnotherLabel() {
        return this.isBatchRunning ? 'Waiting for current batch…' : 'Upload Another File';
    }

    // Phrased as this upload's own batch on the done screen, since that is what the user
    // just started and almost certainly what is running.
    get doneProgressDetail() {
        if (!this.isBatchRunning) return '';
        const p = this.inFlightProgress;
        if (p.isPreparing) {
            return 'Starting up and working out how much there is to do.';
        }
        return `${p.itemsProcessed} of ${p.totalItems} batches processed (${p.percentComplete}%).`;
    }

    // True once a batch that was running has finished while the user watched the done screen.
    get hasBatchFinished() {
        return this.finalizeResult?.autoStarted === true && !this.isBatchRunning;
    }

    async refreshInFlightProgress() {
        try {
            this.inFlightProgress = await getInFlightBatchProgress();
        } catch (e) {
            // A failed progress check must never block the upload screen: the server-side guard
            // still refuses a genuine collision, so the worst case here is losing the warning,
            // not losing the protection.
            this.inFlightProgress = null;
            this.stopInFlightPolling();
            return;
        }

        if (this.isBatchRunning) {
            this.startInFlightPolling();
        } else {
            this.stopInFlightPolling();
        }
    }

    startInFlightPolling() {
        if (this.inFlightPollId) return;
        this.inFlightPollId = setInterval(() => this.refreshInFlightProgress(), IN_FLIGHT_POLL_MS);
    }

    stopInFlightPolling() {
        if (!this.inFlightPollId) return;
        clearInterval(this.inFlightPollId);
        this.inFlightPollId = null;
    }

    // ─── Step getters ───

    get isSelectStep()    { return this.step === 'select'; }
    get isReviewStep()    { return this.step === 'review'; }
    get isUploadingStep() { return this.step === 'uploading'; }
    get isDoneStep()      { return this.step === 'done'; }

    get hasError()        { return this.errorMessage !== ''; }
    get hasRowErrors()    { return this.rowErrors.length > 0; }
    get hasWarnings()     { return this.fileWarnings.length > 0; }
    get hasDuplicates()   { return this.duplicateEmails.length > 0; }

    get validRowCount()     { return this.rows.length; }
    get rowErrorCount()     { return this.rowErrors.length; }
    get duplicateCount()    { return this.duplicateEmails.length; }
    get visibleRowErrors()  { return this.rowErrors.slice(0, MAX_ERRORS_SHOWN); }
    get hiddenErrorCount()  { return Math.max(0, this.rowErrors.length - MAX_ERRORS_SHOWN); }
    get hasHiddenErrors()   { return this.hiddenErrorCount > 0; }
    get canUpload()         { return this.validRowCount > 0; }
    get canUploadDisabled() { return !this.canUpload; }

    get uploadButtonLabel() {
        return this.autoProcessEnabled
            ? `Upload & Process ${this.validRowCount} Row(s)`
            : `Upload ${this.validRowCount} Row(s)`;
    }

    // ─── Upload progress getters ───

    get uploadPercent() {
        if (!this.validRowCount) return 0;
        return Math.round((this.savedCount / this.validRowCount) * 100);
    }

    get uploadProgressLabel() {
        return `${this.savedCount} / ${this.validRowCount} rows saved (${this.uploadPercent}%)`;
    }

    get uploadProgressStyle() { return `width: ${this.uploadPercent}%;`; }

    // ─── Done-step getters ───

    // Leads with the outcome rather than "Upload complete". The previous wording opened with
    // the word "complete" in both cases, so a blocked upload read as a success at a glance,
    // which is how VBU-0029's rows sat unprocessed while its owner believed it had started.
    //
    // Tracks the live batch state rather than only what happened at upload time. A fixed
    // "processing started" heading stayed on screen after the batch had finished, contradicting
    // the panel below it, which is the sort of mixed signal this whole change exists to remove.
    get doneHeading() {
        if (!this.finalizeResult?.autoStarted) return 'Rows uploaded, but the batch has NOT started';
        return this.isBatchRunning
            ? 'Rows uploaded, batch is processing'
            : 'Rows uploaded and batch finished';
    }

    // Warning rather than info when the batch did not start: it needs a follow-up action, and
    // an info icon alongside the word "uploaded" reads as reassurance.
    get doneIconName()    { return this.finalizeResult?.autoStarted ? 'utility:success' : 'utility:warning'; }
    get doneIconVariant() { return this.finalizeResult?.autoStarted ? 'success' : 'warning'; }

    // ─── File selection & parsing ───

    async handleFileChange(event) {
        const file = event.target.files && event.target.files[0];
        if (!file) return;

        this.resetState();
        this.isParsing = true;
        this.fileName = file.name;
        // Per BG (2026-07-10): the batch reference is no longer in the CSV — it is
        // auto-generated as <file name>-<YYYYMMDD>. Since 2026-07-29 it is the ONLY
        // reference for the file — no per-type suffix — so a mixed-type file lands on
        // one VisaBatchUpload__c record.
        this.batchReference = this.buildBatchReference(file.name);

        try {
            const buffer = await file.arrayBuffer();
            this.fileChecksum = await this.computeSha256(buffer);

            const text = this.decodeBuffer(buffer);
            this.parseAndValidate(text);

            if (this.validRowCount === 0 && this.rowErrors.length === 0) {
                this.errorMessage = 'No data rows found in the file.';
                return;
            }

            await this.runPreflight();
            this.step = 'review';
        } catch (error) {
            this.errorMessage = this.extractMessage(error);
        } finally {
            this.isParsing = false;
        }
    }

    // Excel "Unicode Text" exports are UTF-16 — detect via BOM instead of assuming UTF-8
    decodeBuffer(buffer) {
        const bytes = new Uint8Array(buffer);
        if (bytes[0] === 0xff && bytes[1] === 0xfe) return new TextDecoder('utf-16le').decode(buffer);
        if (bytes[0] === 0xfe && bytes[1] === 0xff) return new TextDecoder('utf-16be').decode(buffer);
        return new TextDecoder('utf-8').decode(buffer);
    }

    // SHA-256 hex digest of the raw file bytes — the storage-free audit fingerprint
    async computeSha256(buffer) {
        const digest = await crypto.subtle.digest('SHA-256', buffer);
        return Array.from(new Uint8Array(digest))
            .map(byte => byte.toString(16).padStart(2, '0'))
            .join('');
    }

    // Parses the CSV text (RFC 4180: quoted fields, escaped quotes, CRLF), normalizes
    // cardholder-type aliases and names, and populates this.rows (all valid rows, any
    // mix of cardholder types, in original file order) plus rowErrors / duplicateEmails.
    parseAndValidate(text) {
        const table = this.parseCsvText(text);
        if (table.length < 2) {
            throw new Error('The file must contain a header row and at least one data row.');
        }

        // Normalize: trim, lowercase, drop a trailing "__c" (field-API-name headers
        // like Email__c), then strip everything but [a-z0-9]
        const propByColumn = table[0].map(header =>
            HEADER_MAP[header.trim().toLowerCase().replace(/__c$/, '').replace(/[^a-z0-9]/g, '')] || null
        );
        const mappedProps = propByColumn.filter(Boolean);
        const missing = REQUIRED_HEADERS.filter(required => !mappedProps.includes(required));
        if (missing.length) {
            const found = table[0].map(header => `"${header.trim()}"`).join(', ');
            throw new Error(`Missing required column(s): ${missing.join(', ')}. Expected headers: FirstName, LastName, Email, CardholderType, IsEligibleForCompStay. Headers found in the file: ${found}.`);
        }

        const ignoredHeaders = table[0].filter((header, column) => !propByColumn[column]);
        if (ignoredHeaders.length) {
            this.fileWarnings.push(`Ignored column(s) not part of the line-item mapping: ${ignoredHeaders.map(header => `"${header.trim()}"`).join(', ')}.`);
        }

        const seenEmails = new Set();
        const validRows = [];
        let namesScrubbedCount = 0;
        let namesRepairedCount = 0;

        for (let index = 1; index < table.length; index++) {
            const cells = table[index];
            if (cells.length === 1 && cells[0].trim() === '') continue; // blank line

            const row = {};
            propByColumn.forEach((prop, column) => {
                if (prop) row[prop] = (cells[column] ?? '').trim();
            });
            // Prefer the file's own RowNumber column; fall back to file position (1-based)
            const fileRowNumber = parseInt(row.rowNumber, 10);
            const rowNumber = Number.isFinite(fileRowNumber) ? fileRowNumber : index;
            row.rowNumber = rowNumber;

            row.rawCardholderType = row.cardholderType;
            row.cardholderType = this.normalizeCardholderType(row.cardholderType);
            // Repair mojibake (e.g. "ZoÃ«" -> "Zoë") BEFORE stripping non-romanized
            // characters — otherwise the strip pass would drop the corrupted second
            // byte and leave a still-wrong "ZoÃ" instead of the correct "Zoë".
            const repairedFirstName = this.repairMojibake(row.firstName);
            const repairedLastName = this.repairMojibake(row.lastName);
            if (repairedFirstName !== row.firstName || repairedLastName !== row.lastName) {
                namesRepairedCount++;
            }
            row.firstName = this.stripNonRomanized(repairedFirstName);
            row.lastName = this.stripNonRomanized(repairedLastName);
            if ((repairedFirstName && repairedFirstName !== row.firstName) || (repairedLastName && repairedLastName !== row.lastName)) {
                namesScrubbedCount++;
            }

            const reason = this.validateRow(row);
            if (reason) {
                this.rowErrors.push({ rowNumber, reason });
                continue;
            }

            const emailKey = row.email.toLowerCase();
            if (seenEmails.has(emailKey)) {
                this.duplicateEmails.push({ rowNumber, email: row.email });
                continue;
            }
            seenEmails.add(emailKey);

            row.eligibleForCompStay = TRUTHY_FLAGS.includes((row.eligibleForCompStay || '').toLowerCase());
            row.batchReference = this.batchReference;
            validRows.push(row);
        }

        if (namesRepairedCount > 0) {
            this.fileWarnings.push(`Garbled character encoding was corrected in ${namesRepairedCount} row(s)' Name fields (e.g. "Ã«" restored to "ë").`);
        }
        if (namesScrubbedCount > 0) {
            this.fileWarnings.push(`Non-romanized characters were removed from ${namesScrubbedCount} row(s)' Name fields.`);
        }

        this.rows = validRows;
    }

    // Accepts ONLY the short codes (VIPP/VI), case-insensitively (2026-07-27, per BG:
    // the long-form values are no longer valid file input). Returns null when
    // unrecognized — including a literal "VISA VIP A"/"VISA VIP B" — rather than
    // falling back to the raw value, so validateRow's equality check below can't be
    // coincidentally satisfied by a long-form value matching the internal constant.
    normalizeCardholderType(raw) {
        const key = (raw || '').trim().toLowerCase().replace(/[^a-z0-9]/g, '');
        return CARDHOLDER_TYPE_ALIASES[key] || null;
    }

    stripNonRomanized(value) {
        if (!value) return value;
        return value.replace(NON_ROMANIZED_PATTERN, '').replace(/\s{2,}/g, ' ').trim();
    }

    // Reverses "UTF-8 saved/re-opened as Latin-1" mojibake (2026-07-27, found in a BG
    // sample file — "ZoÃ«" instead of "Zoë", "RenÃ©e" instead of "Renée"). Each
    // mojibake character is byte-for-byte identical to one byte of the original
    // character's UTF-8 encoding, so reinterpreting the string's char codes as raw
    // bytes and decoding THOSE as UTF-8 recovers the original text. No-op (returns
    // the input unchanged) whenever the string isn't shaped like this specific
    // corruption or doesn't decode to valid UTF-8, so genuine text is never altered.
    repairMojibake(value) {
        if (!value) return value;
        const codePoints = Array.from(value).map(char => char.codePointAt(0));
        if (codePoints.some(code => code > 0xff)) return value;
        try {
            const bytes = Uint8Array.from(codePoints);
            return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
        } catch (error) {
            return value;
        }
    }

    validateRow(row) {
        if (!row.email) return 'Email is blank.';
        if (!/^\S+@\S+\.\S+$/.test(row.email)) return `Email "${row.email}" is not a valid address.`;
        if (row.cardholderType !== TYPE_VIPA && row.cardholderType !== TYPE_VIPB) {
            return `Cardholder Type "${row.rawCardholderType}" must be "${TYPE_VIPA}" or "${TYPE_VIPB}" — long-form values are no longer accepted.`;
        }
        // Strict per BG (2026-07-13): only Y or N (case-insensitive) — blanks and
        // legacy true/false values error out rather than silently defaulting.
        const compStayFlag = (row.eligibleForCompStay || '').toLowerCase();
        if (compStayFlag !== 'y' && compStayFlag !== 'n') {
            return `IsEligibleForCompStay "${row.eligibleForCompStay}" must be "Y" or "N".`;
        }
        return null;
    }

    // Excel exports vary by locale: comma, semicolon, or tab. Pick whichever
    // appears most in the header line (outside quotes).
    detectDelimiter(source) {
        const headerLine = source.split(/\r\n|\r|\n/, 1)[0] || '';
        const bare = headerLine.replace(/"[^"]*"/g, '');
        const counts = [
            { delimiter: ',',  count: (bare.match(/,/g)  || []).length },
            { delimiter: ';',  count: (bare.match(/;/g)  || []).length },
            { delimiter: '\t', count: (bare.match(/\t/g) || []).length }
        ].sort((a, b) => b.count - a.count);
        return counts[0].count > 0 ? counts[0].delimiter : ',';
    }

    // Minimal RFC 4180 parser — handles quoted fields, "" escapes, CR/LF/CRLF,
    // auto-detected delimiter; strips BOM
    parseCsvText(text) {
        const source = text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
        const delimiter = this.detectDelimiter(source);
        const rows = [];
        let cells = [];
        let cell = '';
        let inQuotes = false;

        for (let i = 0; i < source.length; i++) {
            const char = source[i];
            if (inQuotes) {
                if (char === '"') {
                    if (source[i + 1] === '"') { cell += '"'; i++; }
                    else inQuotes = false;
                } else {
                    cell += char;
                }
            } else if (char === '"') {
                inQuotes = true;
            } else if (char === delimiter) {
                cells.push(cell); cell = '';
            } else if (char === '\n' || char === '\r') {
                if (char === '\r' && source[i + 1] === '\n') i++;
                cells.push(cell); cell = '';
                rows.push(cells); cells = [];
            } else {
                cell += char;
            }
        }
        if (cell !== '' || cells.length) { cells.push(cell); rows.push(cells); }
        return rows;
    }

    // ─── Preflight ───

    async runPreflight() {
        // Every distinct cardholder type actually present in the file (1 or 2) — the
        // review screen shows one cap tile per type, all against the SAME upload record.
        const detectedTypes = [TYPE_VIPA, TYPE_VIPB].filter(type =>
            this.rows.some(row => row.cardholderType === type));

        const preflight = await getPreflight({
            voucherTypes: detectedTypes,
            fileChecksum: this.fileChecksum,
            batchReference: this.batchReference
        });

        // Row count per type present in the file (BG feedback: show how many VIPP/VI
        // rows are in the file, same as the pre-consolidation per-group panels did).
        const countsByType = {};
        for (const parsedRow of this.rows) {
            countsByType[parsedRow.cardholderType] = (countsByType[parsedRow.cardholderType] || 0) + 1;
        }
        this.capTiles = (preflight.capsByType || [])
            .map(entry => this.decorateCapTile(entry, countsByType[entry.voucherType] || 0));
        this.autoProcessEnabled = preflight.autoProcessEnabled;
        this.referenceInUse = preflight.referenceInUse;

        // Duplicate file = hard block (per BG, 2026-07-09): reject at preflight so the
        // review screen never opens. saveRows enforces the same rule server-side.
        if (preflight.duplicateUploadNames?.length) {
            throw new Error(`This exact file has already been uploaded as: ${preflight.duplicateUploadNames.join(', ')}. Duplicate files are blocked to keep enrollment data clean. If a re-upload is genuinely required, delete or amend the previous upload record first.`);
        }
        if (preflight.referenceInUse) {
            this.fileWarnings.push(`Batch Reference "${this.batchReference}" already has an upload — these rows will be added to the existing record.`);
        }
    }

    decorateCapTile(entry, rowCount) {
        const remaining = entry.remainingSlots;
        const state = (remaining == null || remaining > 50) ? 'success' : (remaining > 0 ? 'warning' : 'error');
        const percent = entry.cap ? Math.round((entry.issuedCount / entry.cap) * 100) : 0;
        return {
            ...entry,
            rowCount,
            label: entry.voucherType,
            remainingTileClass: `c-vbuc-tile c-vbuc-tile_${state}`,
            capacityPercent: percent,
            capacityLabel: `${entry.issuedCount} / ${entry.cap} allocated (${percent}% full)`,
            progressValueClass: `slds-progress-bar__value c-vbuc-progressFill_${state}`,
            capacityStyle: `width: ${Math.min(100, Math.max(0, percent))}%;`
        };
    }

    // ─── Upload ───

    async handleUpload() {
        this.step = 'uploading';
        this.errorMessage = '';
        this.savedCount = 0;
        this.uploadStageMessage = 'Uploading rows…';

        try {
            for (let start = 0; start < this.rows.length; start += ROWS_PER_CHUNK) {
                const chunk = this.rows.slice(start, start + ROWS_PER_CHUNK)
                    .map(({ batchReference, firstName, lastName, email, cardholderType, eligibleForCompStay, rowNumber, withBanyanId }) =>
                        ({ batchReference, firstName, lastName, email, cardholderType, eligibleForCompStay, rowNumber, withBanyanId }));
                const result = await saveRows({
                    rows: chunk,
                    fileChecksum: this.fileChecksum,
                    uploadId: this.uploadId
                });
                this.uploadId = result.uploadId;
                this.savedCount += result.savedCount;
            }

            this.uploadStageMessage = 'Finalizing…';
            this.finalizeResult = await finalizeUpload({
                uploadId: this.uploadId,
                fileName: this.fileName,
                fileRowCount: this.rows.length,
                fileChecksum: this.fileChecksum
            });

            this.uploadStageMessage = '';
            this.step = 'done';
            // Start watching straight away so the done screen shows this batch advancing and
            // holds the "Upload Another File" button until it clears, rather than letting
            // someone click through and only then find out they are blocked.
            this.refreshInFlightProgress();
        } catch (error) {
            this.errorMessage = `Upload stopped after ${this.savedCount} of ${this.validRowCount} rows: ${this.extractMessage(error)}`
                + (this.savedCount > 0 ? ' Saved rows are Pending — open the upload record and use Process Batch once the issue is resolved.' : '');
            this.step = 'review';
        }
    }

    handleCancelReview() {
        this.resetState();
    }

    // Re-checks for a running batch on the way back to the select screen. This is the exact
    // path that caused VBU-0029: the previous upload's batch is almost always still running
    // when someone clicks straight through to the next file, and without this the block would
    // not appear until the component was reloaded.
    handleUploadAnother() {
        this.resetState();
        this.refreshInFlightProgress();
    }

    handleViewRecord() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: this.uploadId, actionName: 'view' }
        });
    }

    // ─── Helpers ───

    // "FILENAME-<YYYYMMDD>" (local date) — the ONE reference for every row regardless
    // of cardholder type (2026-07-29, single-record consolidation removed the per-type
    // suffix). File name normalization per BG (2026-07-10): uppercase, ".csv" extension
    // dropped, underscores/whitespace converted to hyphens, remaining special characters
    // removed, consecutive hyphens collapsed to one — e.g. "visa_vipa  july.csv" →
    // "VISA-VIPA-JULY-20260710". Same file name uploaded again the same day merges into
    // the existing upload record — the reference-in-use preflight warning surfaces that,
    // and identical bytes are already hard-blocked by the checksum check.
    buildBatchReference(fileName) {
        const base = fileName
            .replace(/\.csv$/i, '')
            .toUpperCase()
            .replace(/[_\s]+/g, '-')
            .replace(/[^A-Z0-9-]/g, '')
            .replace(/-{2,}/g, '-')
            .replace(/^-+|-+$/g, '');
        const now = new Date();
        const stamp = `${now.getFullYear()}${String(now.getMonth() + 1).padStart(2, '0')}${String(now.getDate()).padStart(2, '0')}`;
        return `${base}-${stamp}`;
    }

    resetState() {
        this.step = 'select';
        this.fileName = '';
        this.fileChecksum = '';
        this.rowErrors = [];
        this.duplicateEmails = [];
        this.fileWarnings = [];
        this.batchReference = '';
        this.rows = [];
        this.capTiles = [];
        this.autoProcessEnabled = false;
        this.referenceInUse = false;
        this.savedCount = 0;
        this.uploadId = null;
        this.finalizeResult = null;
        this.uploadStageMessage = '';
        this.errorMessage = '';
    }

    extractMessage(error) {
        return error?.body?.message || error?.message || 'Unexpected error.';
    }
}
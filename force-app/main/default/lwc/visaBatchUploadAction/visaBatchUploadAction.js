/**
 * Quick action LWC for the Visa Batch Upload record page.
 * Displays an upload summary (rows to process, vouchers issued, cap remaining)
 * and triggers the VisaCardholderBatch on confirmation.
 *
 * History:
 * 2026-06-22: DigitalAlchemy
 * Initial version.
 *
 * 2026-07-08: DigitalAlchemy
 * SLDS 2 uplift for future-proofing: canonical alert blueprint markup,
 * semantic summary table with row headers (a11y), removed legacy @track
 * decorators (fields are reactive by default since Spring '20).
 *
 * 2026-07-08: DigitalAlchemy
 * Dashboard redesign per approved mock: Batch Details read-only panel,
 * three KPI stat tiles (Rows to Process / Vouchers Issued / Remaining Slots
 * with success-warning-error states), Program Capacity Status progress bar.
 * New CSS file — SLDS 2 global styling hooks only.
 *
 * 2026-07-08: DigitalAlchemy
 * Guard for missing record context (connectedCallback error instead of endless
 * spinner); meta targets restricted to record surfaces — the utility-bar/global
 * surface is visaBatchUploadCsv, not this component.
 *
 * 2026-07-29: DigitalAlchemy
 * Single-record consolidation: getUploadSummary now returns capBreakdown (a list, one
 * entry per cardholder type actually present) instead of flat issuedCount/cap/
 * remainingSlots — a record can be VoucherType__c = 'Mixed'. Replaced the single-tile
 * cap getters with capTiles, a decorated list driving a for:each in the template (one
 * "Vouchers Issued" + "Remaining Slots" + capacity-bar group per type); the cap-warning
 * banner now lists every type currently within the alert threshold.
 *
 */
import { LightningElement, api, wire } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getUploadSummary from '@salesforce/apex/VisaBatchUploadController.getUploadSummary';
import triggerBatch from '@salesforce/apex/VisaBatchUploadController.triggerBatch';
import getBatchProgress from '@salesforce/apex/VisaBatchUploadController.getBatchProgress';

// Matches the upload screen's cadence. Frequent enough that a long run visibly advances,
// infrequent enough not to hammer the server across the twenty-five minutes a large file takes.
const PROGRESS_POLL_MS = 6000;

const CAP_ALERT_THRESHOLD = 50;

export default class VisaBatchUploadAction extends LightningElement {

    @api recordId;

    summary = {};
    isLoading = true;
    isProcessing = false;
    hasError = false;
    errorMessage = '';

    _wiredSummary;

    // Without a recordId (component dropped on a non-record surface) the wire below
    // never fires — fail with a message instead of an endless spinner.
    connectedCallback() {
        if (!this.recordId) {
            this.errorMessage = 'This action needs a Visa Batch Upload record. Open it from a Visa Batch Upload record page — or use the Visa CSV Upload tab/utility to start a new upload.';
            this.hasError     = true;
            this.isLoading    = false;
            return;
        }
        this.refreshProgress();
    }

    disconnectedCallback() {
        this.stopProgressPolling();
    }

    // ─── Batch progress ───

    progress = null;
    progressPollId = null;

    get isBatchRunning() {
        return this.progress?.isRunning === true;
    }

    get progressPercent() {
        return this.progress?.percentComplete ?? 0;
    }

    // Counts only, no time estimate. Chunk durations vary too much to predict honestly.
    get progressDetail() {
        if (!this.isBatchRunning) return '';
        if (this.progress.isPreparing) {
            return 'Starting up and working out how much there is to do.';
        }
        return `${this.progress.itemsProcessed} of ${this.progress.totalItems} batches processed `
            + `(${this.progress.percentComplete}%).`;
    }

    async refreshProgress() {
        try {
            this.progress = await getBatchProgress({ uploadId: this.recordId });
        } catch (e) {
            // Progress is supplementary — losing it must not break the action screen, which
            // still has to let someone start or reprocess a batch.
            this.progress = null;
            this.stopProgressPolling();
            return;
        }

        if (this.isBatchRunning) {
            this.startProgressPolling();
        } else {
            this.stopProgressPolling();
            // The run has just finished, so the summary counts on screen are now stale.
            if (this._wiredSummary) refreshApex(this._wiredSummary);
        }
    }

    startProgressPolling() {
        if (this.progressPollId) return;
        this.progressPollId = setInterval(() => this.refreshProgress(), PROGRESS_POLL_MS);
    }

    stopProgressPolling() {
        if (!this.progressPollId) return;
        clearInterval(this.progressPollId);
        this.progressPollId = null;
    }

    @wire(getUploadSummary, { uploadId: '$recordId' })
    wiredSummary(result) {
        this._wiredSummary = result;
        if (result.data) {
            this.summary   = result.data;
            this.isLoading = false;
            this.hasError  = false;
        } else if (result.error) {
            this.errorMessage = result.error.body?.message || 'Failed to load upload summary.';
            this.hasError     = true;
            this.isLoading    = false;
        }
    }

    // ─── Cap tiles (one per cardholder type present — a record can be Mixed) ───
    // success: healthy headroom · warning: within alert threshold · error: cap passed

    get capTiles() {
        return (this.summary.capBreakdown || []).map(entry => {
            const state = entry.remainingSlots == null || entry.remainingSlots > CAP_ALERT_THRESHOLD
                ? 'success'
                : (entry.remainingSlots > 0 ? 'warning' : 'error');
            const percent = entry.cap ? Math.round((entry.issuedCount / entry.cap) * 100) : 0;
            return {
                ...entry,
                state,
                // Two tiles render per type (Vouchers Issued + Remaining Slots) — each
                // needs its own unique for:each key since both are siblings in the same
                // iteration.
                keyIssued           : `${entry.voucherType}-issued`,
                keyRemaining        : `${entry.voucherType}-remaining`,
                remainingTileClass  : `c-vbua-tile c-vbua-tile_${state}`,
                remainingValueClass : state === 'success' ? 'c-vbua-tileValue' : `c-vbua-tileValue c-vbua-tileValue_${state}`,
                remainingIconName   : { success: 'utility:success', warning: 'utility:warning', error: 'utility:error' }[state],
                remainingIconVariant: state,
                remainingCaption    : { success: 'Available', warning: 'Running low', error: 'Cap exceeded' }[state],
                capacityPercent     : percent,
                capacityLabel       : `${entry.issuedCount} / ${entry.cap} allocated (${percent}% full)`,
                // Bar width clamps at 100 even when the monitoring-only cap is exceeded
                progressStyle       : `width: ${Math.min(100, Math.max(0, percent))}%;`,
                progressValueClass  : `slds-progress-bar__value c-vbua-progressFill_${state}`
            };
        });
    }

    // ─── Banners & footer ───

    get capWarningTiles() {
        return this.capTiles.filter(tile => tile.state === 'warning');
    }

    get showCapWarning() {
        return this.capWarningTiles.length > 0;
    }

    get isAlreadyProcessed() {
        return this.summary.status === 'Processing'
            || this.summary.status === 'Complete'
            || this.summary.status === 'Complete with Errors';
    }

    get canReprocess() {
        return this.summary.status === 'Complete with Errors';
    }

    get isButtonDisabled() {
        return this.isProcessing || this.summary.status === 'Processing';
    }

    get processButtonLabel() {
        if (this.isProcessing) return 'Processing...';
        if (this.summary.status === 'Complete with Errors') return 'Reprocess Failed';
        return 'Process Batch';
    }

    handleCancel() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    handleProcess() {
        this.isProcessing = true;
        triggerBatch({ uploadId: this.recordId })
            .then(jobId => {
                this.dispatchEvent(new ShowToastEvent({
                    title   : 'Batch Started',
                    message : 'Batch job submitted successfully. Job ID: ' + jobId,
                    variant : 'success'
                }));
                refreshApex(this._wiredSummary);
                this.dispatchEvent(new CloseActionScreenEvent());
            })
            .catch(error => {
                this.dispatchEvent(new ShowToastEvent({
                    title   : 'Error',
                    message : error.body?.message || 'Failed to start batch.',
                    variant : 'error',
                    mode    : 'sticky'
                }));
            })
            .finally(() => {
                this.isProcessing = false;
            });
    }
}
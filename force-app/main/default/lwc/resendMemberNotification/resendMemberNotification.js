/**
 * Quick Action LWC for manually re-sending the enrollment email notification
 * to a LoyaltyProgramMember in Pending Activation status.
 * Delegates to ResendEnrollmentNotificationService via Apex.
 *
 * History:
 * 2026-06-19: DigitalAlchemy
 * Initial version.
 *
 */
import { LightningElement, api, track } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import resendNotification from '@salesforce/apex/ResendEnrollmentNotificationService.resendNotification';

export default class ResendMemberNotification extends LightningElement {
    @api recordId;
    @track isProcessing = false;
    @track isDone = false;
    @track resultMessage = '';
    @track resultIcon = '';

    handleSend() {
        this.isProcessing = true;
        resendNotification({ loyaltyMemberId: this.recordId })
            .then(result => {
                this.resultMessage = result.message;
                this.resultIcon = result.success ? 'utility:success' : 'utility:error';
                this.isDone = true;
            })
            .catch(error => {
                this.resultMessage = error?.body?.message || error?.message || 'An unexpected error occurred.';
                this.resultIcon = 'utility:error';
                this.isDone = true;
            })
            .finally(() => {
                this.isProcessing = false;
            });
    }

    handleCancel() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }
}
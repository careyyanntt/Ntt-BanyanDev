/**
 * Displays loyalty membership details for a guest account including status, tier, and progress.
 * Provides a Resend Notification action for members in Pending Activation status.
 *
 * History:
 * 2026-06-19: DigitalAlchemy
 * Added Resend Enrollment Notification button and fixed MemberStatus display (was hardcoded "Active").
 *
 * 2026-06-23: DigitalAlchemy
 * Stay progress bar gates on FastTrackEligible__c + FastTrackExpiryDate__c; threshold value
 * read from LoyaltyTier.FastTrackThreshold__c via progress.nextLevel.
 *
 * 2026-07-22: DigitalAlchemy
 * Added Visa partner tag badges next to the tier name (UAT fix — the tag never reached the
 * portal). Gated on Tag__c non-blank and TagExpiryDate__c still in the future, since
 * VisaTagRemovalBatch may not have cleared an expired tag yet when the portal renders.
 *
 * 2026-07-28: DigitalAlchemy
 * Layout polish: widened the membership-number column and rebalanced the status-badge
 * column (1-of-4 -> 4-of-12) to match; Birth Date row reordered above Member Since. Resend
 * button relabeled "Resend Email" (was "Resend Enrollment Notification") and moved to sit
 * directly under the status badge instead of its own row above the name fields — UAT
 * feedback was that the old placement read as unrelated to the Pending Activation status.
 * showResendButton gating (isHaveMember && MemberStatus === 'Pending Activation') unchanged.
 *
 * 2026-07-28: DigitalAlchemy
 * Held off the UI layout changes after a portal demo: reverted the Birth Date row (back to
 * its original single-column layout/position, no longer reordered above Member Since) and
 * the Resend button (back to its own full-width row, no longer under the status badge).
 * Kept the membership-number/status column width change. Button relabeled a third time —
 * "Resend Activation Email" (was briefly "Resend Email", originally "Resend Enrollment
 * Notification") — per BG naming preference.
 *
 * 2026-07-30: DigitalAlchemy
 * Split the two "Member Since" labels, which both showed LoyaltyMemberTier.EffectiveDate
 * (re-dates on every tier change, so it silently drifted away from the member's actual
 * join date once any upgrade/downgrade happened). The field below Birth Date is now
 * "Member Enrolment Date", mapped to the new enrollmentDate property (LoyaltyProgramMember.
 * EnrollmentDate via this.member — already queried by LoyaltyMembershipSelector.
 * selectLoyaltyProgramMember, just not previously bound in this component). The field below
 * the Tier name is now "Tier Change Date", mapping unchanged (still tier.EffectiveDate).
 *
 */
import { LightningElement, api, wire, track } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getMemberInfo from '@salesforce/apex/CustomerMembershipDetail.getGuestMemberDetail';
import resendNotification from '@salesforce/apex/ResendEnrollmentNotificationService.resendNotification';

export default class MembershipDetail extends LightningElement {
    @api recordId;
    @track guest;
    @track member;
    @track tier;
    @track masterTiers
    @track benefits
    @track isLoading = true;
    @track progress;
    @track statusCss = 'slds-col slds-size_4-of-12 default-color status-box slds-text-align_center';
    @track memberStatus = '-';
    @track isResending = false;
    isHaveMember = false;
    isHaveTier = false;
    membershipNumber = '-';
    membershipTier = '-';
    name = '';
    enrollmentDate;
    effectiveDate;
    expirationDate;
    @track visaTags = [];

    get showResendButton() {
        return this.isHaveMember && this.memberStatus === 'Pending Activation';
    }

    get hasVisaTags() {
        return this.visaTags.length > 0;
    }

    @wire(getMemberInfo, { accountId: '$recordId' })
        wiredCases({ error, data }) {
            if (data) {
                // console.log('membership data : ',data );
                this.guest = data['guest'];
                this.member = data['member'];
                this.tier = data['tier'];
                this.masterTiers = data['masterTier'];
                this.benefits = data['benefits'];
                this.isHaveMember = this.member.Id != null;
                this.isHaveTier = this.tier.Id != null;
                if(this.member.MembershipNumber != null) this.membershipNumber =this.member.MembershipNumber;
                if(this.tier.Name != null) this.membershipTier =this.tier.Name;
                if(this.member.MemberStatus == 'Active') this.statusCss = 'slds-col slds-size_4-of-12 active-color status-box slds-text-align_center';
                if(this.member.MemberStatus == 'Pending Activation') this.statusCss = 'slds-col slds-size_4-of-12 not-activate-color status-box slds-text-align_center';
                this.memberStatus = this.member.MemberStatus;

                this.name = this.guest.Name;
                this.enrollmentDate = this.member.EnrollmentDate;
                this.effectiveDate = this.tier.EffectiveDate;
                this.expirationDate = this.tier.TierExpirationDate;
                this.setUpTierProgress();
                this.setUpVisaTags();
                this.isLoading = false;
            } else if (error) {

            }
    }

    handleResendNotification() {
        this.isResending = true;
        resendNotification({ loyaltyMemberId: this.member.Id })
            .then(result => {
                if (result.success) {
                    this.dispatchEvent(new ShowToastEvent({ title: 'Success', message: result.message, variant: 'success' }));
                } else {
                    this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: result.message, variant: 'error' }));
                }
            })
            .catch(error => {
                const msg = error?.body?.message || error?.message || 'An unexpected error occurred.';
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
            })
            .finally(() => {
                this.isResending = false;
            });
    }

    setUpTierProgress(){
        this.progress = {};
        let nextLevel = this.masterTiers.findIndex( object => object.Name === this.tier.Name)+1;
        this.progress.nextLevel = nextLevel<this.masterTiers.length?this.masterTiers[nextLevel]:this.masterTiers[nextLevel-1];
        this.progress.currentSpend  = (this.guest.Spend_Amount__c?this.guest.Spend_Amount__c:0);
        this.progress.currentStay   = (this.guest.Number_of_Stays__c?this.guest.Number_of_Stays__c:0);
        this.progress.spendProgress = (this.progress.currentSpend/this.progress.nextLevel.MinimumSpend__c)*100;

        const fastTrackExpiry = this.member.FastTrackExpiryDate__c ? new Date(this.member.FastTrackExpiryDate__c) : null;
        const isFastTrackActive = this.member.FastTrackEligible__c && fastTrackExpiry != null && fastTrackExpiry >= new Date();
        const effectiveMinStay = (isFastTrackActive && this.progress.nextLevel.FastTrackThreshold__c != null)
            ? this.progress.nextLevel.FastTrackThreshold__c
            : this.progress.nextLevel.MinimumStay__c;
        this.progress.stayProgress  = (this.progress.currentStay / effectiveMinStay) * 100;

        // console.log('progress' ,JSON.stringify(this.progress));
    }

    setUpVisaTags(){
        const tagExpiry = this.member.TagExpiryDate__c ? new Date(this.member.TagExpiryDate__c) : null;
        const isTagActive = this.member.Tag__c && tagExpiry != null && tagExpiry >= new Date();
        this.visaTags = isTagActive
            ? this.member.Tag__c.split(';').map(label => ({ key: label, label }))
            : [];
    }

}
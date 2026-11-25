import { LightningElement, api, wire, track } from 'lwc';
import getVoucher from '@salesforce/apex/CustomerMembershipDetail.getMemberVoucher';
import VoucherRedemption from "c/customerVoucherRedemption";


export default class CustomerVouchers extends LightningElement {
    @api recordId;
    @track vouchers;
    
    @track activeVouchers;
    @track usedVouchers;
    @track expiredVouchers;

    @track activeSections = ['ActiveVoucher'];

    @wire(getVoucher, { accountId: '$recordId' })
        wiredVouchers({ error, data }) {
        if (data) {
            this.vouchers = data.map( item =>({
                ...item, 
                isDisabledRedeem: item.Status !== 'Issued'
            }));

            this.activeVouchers = this.vouchers.filter( voucher => voucher.Status === 'Issued');
            this.usedVouchers   = this.vouchers.filter( voucher => voucher.Status === 'Redeemed');
            this.expiredVouchers = this.vouchers.filter( voucher => voucher.Status === 'Expired');

            // console.log('voucher data ',data);
            // console.log('active ',JSON.stringify(this.activeVouchers))
            // console.log('used ',JSON.stringify(this.usedVouchers))
            // console.log('expired ',JSON.stringify(this.expiredVouchers))
        }
    }

    handleRedeemVoucher(event){
        const voucherId = event.target.name;
        // console.log('voucher name ',event.target.name);
        VoucherRedemption.open({ voucherId:voucherId}).then((result)=>{
            // console.log('open modal');
        });
    }
    
}
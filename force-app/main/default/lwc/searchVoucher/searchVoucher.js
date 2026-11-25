import { LightningElement,track,api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import searchVoucher from '@salesforce/apex/VoucherController.searchVoucher';
import checkRedemptionEligibility from '@salesforce/apex/VoucherController.checkRedemptionEligibility'; // 新增引入
import VoucherRedemption from "c/customerVoucherRedemption";


const getRowActions = (row) => {
    return [
        { 
            label: 'Redeem', 
            name: 'Redeem',
            disabled: row.Status === 'Redeemed' || row.Status === 'Expired'
        },
    ];
};


//const actions = [
//    { label: 'Redeem', name: 'Redeem' },
//];
const COLUMNS = [
    { label: 'Voucher Code', fieldName: 'VoucherCode', type: 'text' },
    { label: 'Voucher Name', fieldName: 'VoucherName', type: 'text' },
    { label: 'Guest Name', fieldName: 'GuestName', type: 'text' },
    { label: 'Status', fieldName: 'Status', type: 'text' },
    { label: 'Issue Date', fieldName: 'EffectiveDate', type: 'date' },
    { label: 'Expiry Date', fieldName: 'ExpirationDate', type: 'date' },
    { label: 'Redeemed Date', fieldName: 'RedeemedDate__c', type: 'date' },
    { label: 'Redeemed Property', fieldName: 'RedeemedProperty' },


    //{
    //    type: 'action',
    //    typeAttributes: { rowActions: actions },
    //},
    {
        type: 'action',
        typeAttributes: { rowActions: { fieldName: 'rowActions' } },
    },

];
export default class SearchVoucher extends LightningElement {
    @track searchOptions = [
        {'value':'VoucherCode','label':'Voucher Code'},
        {'value':'MemberId','label':'Membership ID'}
    ]
    @track searchField = 'VoucherCode';
    @track searchTerm;
    @track vouchers;
    columns = COLUMNS;

    handleSearchFieldChange(event){
        const searchKey = event.target.value;
        this.searchField = searchKey;
        this.clearAllSearchTerm();
    }
    handleSearchTermChange(event) {
        const searchKey = event.target.value;
        this.searchTerm = searchKey;
    }
    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        // console.log(actionName );
        switch (actionName) {
            case 'Redeem':
                // console.log(JSON.stringify(row) );
                this.handleRedeemVoucher(row.Id);
                break;
            default:
        }
    }
    searchVoucher(){
        let searchRequest = {
            searchTerm : this.searchTerm,
            searchField : this.searchField
        };
        searchVoucher({ searchRequest:searchRequest})
        .then(data => {
            if (data) {
                this.vouchers = data.map(voucher => ({
                    ...voucher,
                    VoucherName: voucher.VoucherDefinition.Name,
                    VoucherDescription: voucher.VoucherDefinition.Description,
                    GuestName: voucher.Contact.Account.Name,
                    RedeemedProperty: voucher.RedeemedProperty__c!=null?voucher.RedeemedProperty__r.Name:null,
                    rowActions: getRowActions(voucher)
                }));
            } 
        });
    }
    async handleRedeemVoucher(voucherId){
        try {
            // console.log('checkRedemptionEligibility');
            const checkRes = await checkRedemptionEligibility({ voucherId: voucherId });
            if (!checkRes.isSuccess) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Redemption Denied',
                        message: checkRes.message,
                        variant: 'error'
                    })
                );
                return; 
            }

            const result = await VoucherRedemption.open({ voucherId:voucherId, label: "Redeem Voucher" });
            // console.log('refresh',result);
            if(result && result.isSuccess){
                this.searchVoucher();
            }
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Redemption Denied',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                })
            );
        }
    }
    
    clearAllSearchTerm(){
        this.searchTerm = '';
    }
}
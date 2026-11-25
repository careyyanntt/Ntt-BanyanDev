/**
 * Guest and member search for the Service Cloud home page and the Employee Portal.
 * Searches by name, phone, email or withBanyan ID and lists the matching guests.
 *
 * History:
 * 2026-09-25: DigitalAlchemy
 * Added the phone column, click-to-sort on every column, 20-per-page paging and a
 * two-character minimum on the search term (Service Cloud BR02).
 *
 */
// accountSearchLWC.js
import { LightningElement, track, wire,api } from 'lwc';
import searchAccounts from '@salesforce/apex/CustomerSearchController.searchCustomers';
import searchAccountBySearchTerm from '@salesforce/apex/CustomerSearchController.searchCustomersBySearchTerm';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import EnrollmentAction from "c/membershipEnrollment";

const PAGE_SIZE = 20;
const MIN_SEARCH_LENGTH = 2;

const COLUMNS = [

    {
        label: 'withBanyan ID',
        fieldName: 'NameUrl',
        type: 'url',
        sortable: true,
        typeAttributes: { label: { fieldName: 'membershipNumber' }, target: '_self' }
    },
    { label: 'Title', fieldName: 'title', type: 'text', sortable: true },
    { label: 'First Name', fieldName: 'firstName', type: 'text', sortable: true },
    { label: 'Last Name', fieldName: 'lastName', type: 'text', sortable: true },
    { label: 'Email', fieldName: 'email', type: 'email', sortable: true },
    { label: 'Phone', fieldName: 'phone', type: 'phone', sortable: true },
    { label: 'Tier', fieldName: 'tier', type: 'text', sortable: true },
    { label: 'Join Since', fieldName: 'joinSince', type: 'date', sortable: true },
];
// {
//         label: 'Account Name',
//         fieldName: 'NameUrl',
//         type: 'url',
//         typeAttributes: { label: { fieldName: 'Name' }, target: '_self' }
//     },

export default class AccountSearchLWC extends NavigationMixin(LightningElement) {
    @api isMemberSearch;
    @track accounts;
    columns = COLUMNS;
    // Client-side paging and sorting over the full result set held in `accounts`
    @track currentPage = 1;
    @track sortedBy = 'lastName';
    @track sortedDirection = 'asc';

    get pagedAccounts() {
        if (!this.accounts) return [];
        const start = (this.currentPage - 1) * PAGE_SIZE;
        return this.accounts.slice(start, start + PAGE_SIZE);
    }
    get totalPages() {
        return this.accounts ? Math.max(1, Math.ceil(this.accounts.length / PAGE_SIZE)) : 1;
    }
    get hasMultiplePages() {
        return this.totalPages > 1;
    }
    get isFirstPage() {
        return this.currentPage <= 1;
    }
    get isLastPage() {
        return this.currentPage >= this.totalPages;
    }
    get pageLabel() {
        const total = this.accounts ? this.accounts.length : 0;
        return `Page ${this.currentPage} of ${this.totalPages} (${total} guests)`;
    }
    @track isSearchedAndNoCustomer = false;
    searchTerm = '';
    searchFirstName = '';
    searchLastName = '';
    @api lastSearchKey = '';
    @api placeHolder = 'Enter Guest Information';
    @track selectedAccountIds = []; 
    @track seachField = '';
    searchOptions = [
        {'value':'', 'label':'-- Select Option --'},
        {'value':'Name', 'label':'Name'},
        {'value':'Phone', 'label':'Phone'},
        {'value':'Email', 'label':'Email'},
        {'value':'ID', 'label':'withBanyan ID'}
    ];

    get isMergeButtonDisabled() {
        return this.selectedAccountIds.length === 0 || this.selectedAccountIds.length === 1;
    }
    @track isDisabledSearchKey = true;
    @track isSearchByName = false;

    @api isLoaded = false;
    @api modalName = 'Guest Search';
    @api labelSearch = 'Search For Guest';
    @api fieldPlaceHolder = 'Enter Guest Information';

    connectedCallback() {
        this.isLoaded = true;
        if(this.isMemberSearch){
            this.modalName = 'Member Search'
            this.labelSearch = 'Search For Member';
            this.fieldPlaceHolder = 'Enter Member Information';
        }
    }

    handleSearchTermChange(event) {
        window.clearTimeout(this.delayTimeout);
        const searchKey = event.target.value;
        this.delayTimeout = setTimeout(() => {
            this.searchTerm = searchKey;
        }, 300); 
    }
    handleSearchFieldChange(event){
        const searchKey = event.target.value;
        this.searchField = searchKey;
        this.isDisabledSearchKey = !Boolean(this.searchField);
        this.isSearchByName = searchKey === 'Name';
        this.clearAllSearchTerm();
        this.handleChangePlaceHolder(this.searchField);
        window.clearTimeout(this.delayTimeout);
    }
    handleSearchFirstName(event) {
        window.clearTimeout(this.delayTimeout);
        const searchKey = event.target.value;
        this.searchFirstName = searchKey;
    }
    handleSearchLastName(event) {
        window.clearTimeout(this.delayTimeout);
        const searchKey = event.target.value;
        this.searchLastName = searchKey;
    }
    handleChangePlaceHolder(searchField){
        // console.log('search field ',searchField);
        if(this.isMemberSearch){
            this.placeHolder = 'Enter Member Information';
        }else{
            this.placeHolder = 'Enter Guest Information';
        }
        if(searchField == 'Phone'){
            this.placeHolder = 'Enter Phone';
        }else if(searchField == 'Email'){
            this.placeHolder = 'Enter Email';
        }else if(searchField == 'ID'){
            this.placeHolder = 'Enter withBanyan ID';
        }
    }
    clearAllSearchTerm(){
        this.searchTerm = '';
        this.searchFirstName = '';
        this.searchLastName = '';
    }
    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }
    
    handleRowSelection(event) {
        const selectedRows = event.detail.selectedRows;
        this.selectedAccountIds = selectedRows.map(row => row.Id);
        // console.log('Selected Account IDs:', this.selectedAccountIds);
    }
    handleMerge() {
        if (this.selectedAccountIds.length > 0) {

            this.showToast('Success', `Merge operation simulated for ${this.selectedAccountIds.length} account(s)!`, 'success');
            // Optionally, clear selection or refresh data after a "merge"
            this.template.querySelector('lightning-datatable').selectedRows = [];
            this.selectedAccountIds = [];

        } else {
            this.showToast('Info', 'Please select at least one account to merge.', 'info');
        }
    }
    // Column header click: re-sort the full result set and go back to page 1
    handleSort(event) {
        const { fieldName, sortDirection } = event.detail;
        this.sortedBy = fieldName;
        this.sortedDirection = sortDirection;
        this.accounts = this.sortRows(this.accounts, fieldName, sortDirection);
        this.currentPage = 1;
    }
    // The withBanyan ID column renders a URL, so sort it by the membership number it displays
    sortRows(rows, fieldName, direction) {
        if (!rows) return rows;
        const key = fieldName === 'NameUrl' ? 'membershipNumber' : fieldName;
        const factor = direction === 'desc' ? -1 : 1;
        return [...rows].sort((a, b) => {
            const av = a[key] ?? '';
            const bv = b[key] ?? '';
            if (av === bv) return 0;
            return (av > bv ? 1 : -1) * factor;
        });
    }
    handlePreviousPage() {
        if (!this.isFirstPage) this.currentPage -= 1;
    }
    handleNextPage() {
        if (!this.isLastPage) this.currentPage += 1;
    }
    // True when the entered term is shorter than the minimum for a partial search
    isSearchTermTooShort() {
        if (this.searchField == 'Name') {
            return this.searchFirstName.trim().length < MIN_SEARCH_LENGTH
                && this.searchLastName.trim().length < MIN_SEARCH_LENGTH;
        }
        return this.searchTerm.trim().length < MIN_SEARCH_LENGTH;
    }
    searchGuest(){
        if (this.isSearchTermTooShort()) {
            this.showToast('Search term too short', `Enter at least ${MIN_SEARCH_LENGTH} characters to search.`, 'warning');
            return;
        }
        if(this.searchField == 'Name'){
            this.lastSearchKey = this.searchFirstName+' '+this.searchLastName;
        }else{
            this.lastSearchKey = this.searchTerm;
        }
         

        let searchRequest = {
            searchTerm : this.searchTerm,
            searchFirstName: this.searchFirstName,
            searchLastName: this.searchLastName,
            searchField : this.searchField,
            isMemberSearch : Boolean(this.isMemberSearch)
        };
        // console.log('search Request', JSON.stringify(searchRequest));
        searchAccountBySearchTerm({ searchRequest:searchRequest})
        .then(data => {
            // console.log('pass this 1',data);
            if (data) {
                const rows = data.map(account => ({
                    ...account,
                    NameUrl: `/${account.recordID}`
                }));
                this.accounts = this.sortRows(rows, this.sortedBy, this.sortedDirection);
                this.currentPage = 1;
                // console.log('pass this 2');
                this.selectedAccountIds = [];
            } 
            this.isSearchedAndNoCustomer = !Boolean(data);
        });
    }

    async handleEnrollmentClick() {
        // console.log('open modal');
        const result = await EnrollmentAction.open({label:'Enrollment Member'});
        // console.log(result);
        // console.log('close modal');
        if(result?.recordId){
            this.redirect(result.recordId);
        }

    }
    handleRowAction(event) {
        const row = event.detail.row;
        this.redirect(row.Id);
    }
    redirect(recordId) {
        window.open('/'+recordId,'_self');
        // this[NavigationMixin.Navigate]({
        //     type: 'standard__recordPage',
        //     attributes: {
        //         recordId: recordId,
        //         actionName: 'view'
        //     }
        // });
    }
}
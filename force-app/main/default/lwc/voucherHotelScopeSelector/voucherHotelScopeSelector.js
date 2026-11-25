import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getInitData from '@salesforce/apex/VoucherHotelScopeController.getInitData';
import saveVoucherHotelScope from '@salesforce/apex/VoucherHotelScopeController.saveVoucherHotelScope';

export default class VoucherHotelScopeSelector extends LightningElement {
    _recordId;
    hasInitialized = false;
    _widthPatched = false;

    allHotels = [];
    filteredHotels = [];
    selectedPropertyIds = new Set();
    selectedRowsData = [];

    scopeValue = '';
    scopeOptions = [];

    countryFilter = '';
    brandFilter = '';
    propertyCodeFilter = '';
    nameSearchKey = '';

    countryOptions = [];
    brandOptions = [];

    isLoading = true;
    isSaving = false;

    columns = [
        { label: 'Property Name', fieldName: 'Name', type: 'text' },
        { label: 'Property Code', fieldName: 'Hotel_Id__c', type: 'text' },
        { label: 'Country', fieldName: 'Country_Code__c', type: 'text' },
        { label: 'Brand', fieldName: 'Brand__c', type: 'text' },
        { label: 'Onboarding Date', fieldName: 'Onboarding_Date__c', type: 'Date' },
        { label: 'Offboarding Date', fieldName: 'Offboarding_Date__c', type: 'Date' }
    ];

    @api
    set recordId(value) {
        if (value) { this._recordId = value; this.triggerLoadData(); }
    }
    get recordId() { return this._recordId; }

    @api
    initRecordId(id) {
        if (id) { this._recordId = id; this.triggerLoadData(); }
    }

    triggerLoadData() {
        if (this._recordId && !this.hasInitialized) {
            this.hasInitialized = true;
            this.loadData();
        }
    }

    renderedCallback() {
        this._patchModalShell();
    }

    _patchModalShell() {
        if (this._widthPatched) return;

        const host = this.template.host;
        if (!host) return;

        const modalContainer = host.closest('.slds-modal__container') || document.querySelector('.slds-modal__container');
        if (!modalContainer) return;

        const outerModal = modalContainer.closest('.slds-modal');

        this._widthPatched = true;

        const screenW = (window.screen && window.screen.availWidth) || 1400;
        const screenH = (window.screen && window.screen.availHeight) || 900;

        const modalW = screenW - 20; 
        const modalH = screenH - 20; 

        if (outerModal) {
            outerModal.style.setProperty('padding', '0', 'important');
            outerModal.style.setProperty('margin', '0', 'important');
        }

        modalContainer.style.setProperty('width', `${modalW}px`, 'important');
        modalContainer.style.setProperty('max-width', '100vw', 'important');
        modalContainer.style.setProperty('height', `${modalH}px`, 'important');
        modalContainer.style.setProperty('max-height', '100vh', 'important');
        modalContainer.style.setProperty('overflow', 'hidden', 'important');

        const modalContent = modalContainer.querySelector('.slds-modal__content') || modalContainer.firstElementChild;
        if (modalContent) {
            modalContent.style.setProperty('height', '100%', 'important');
            modalContent.style.setProperty('width', '100%', 'important');
            modalContent.style.setProperty('min-height', '0', 'important');
            modalContent.style.setProperty('overflow', 'hidden', 'important');
            modalContent.style.setProperty('padding', '0', 'important');
            modalContent.style.setProperty('display', 'flex', 'important');
            modalContent.style.setProperty('flex-direction', 'column', 'important');
        }

        let el = host;
        while (el && el !== modalContent) {
            el.style.setProperty('display', 'flex', 'important');
            el.style.setProperty('flex-direction', 'column', 'important');
            el.style.setProperty('flex', '1 1 auto', 'important');
            el.style.setProperty('height', '100%', 'important');
            el.style.setProperty('width', '100%', 'important');
            el.style.setProperty('min-height', '0', 'important');
            el.style.setProperty('overflow', 'hidden', 'important');
            el = el.parentElement;
        }
    }

    async loadData() {
        try {
            const data = await getInitData({ voucherDefinitionId: this._recordId });

            this.scopeValue = data.currentScope || '';
            this.scopeOptions = data.scopeOptions || [];
            this.selectedPropertyIds = new Set(data.selectedPropertyIds || []);
            this.allHotels = (data.properties || []).map(p => ({ ...p }));

            this.buildFilterOptions();
            this.filterHotelsData();
            this.selectedRowsData = Array.from(this.selectedPropertyIds);

            this.isLoading = false;
        } catch (error) {
            this.isLoading = false;
            this.showError(error);
        }
    }

    get selectedCount() { return this.selectedPropertyIds.size; }

    get showHotelSelector() {
        if (!this.scopeValue) return false;
        return this.scopeValue.toLowerCase().replace(/\s/g, '') === 'selectedhotels';
    }

    buildFilterOptions() {
        const countries = new Set();
        const brands = new Set();
        this.allHotels.forEach(h => {
            if (h.Country_Code__c) countries.add(h.Country_Code__c);
            if (h.Brand__c) brands.add(h.Brand__c);
        });
        this.countryOptions = [
            { label: 'All Countries', value: '' },
            ...Array.from(countries).sort().map(c => ({ label: c, value: c }))
        ];
        this.brandOptions = [
            { label: 'All Brands', value: '' },
            ...Array.from(brands).sort().map(b => ({ label: b, value: b }))
        ];
    }

    handleScopeChange(event) { this.scopeValue = event.detail.value; }
    handleCountryChange(event) { this.countryFilter = event.detail.value; this.applyFilters(); }
    handleBrandChange(event) { this.brandFilter = event.detail.value; this.applyFilters(); }
    handlePropertyCodeChange(event) { this.propertyCodeFilter = event.target.value; this.applyFilters(); }
    handleNameSearch(event) { this.nameSearchKey = event.target.value; this.applyFilters(); }

    applyFilters() {
        this.filterHotelsData();
        this.selectedRowsData = Array.from(this.selectedPropertyIds);
    }

    filterHotelsData() {
        const country = this.countryFilter;
        const brand = this.brandFilter;
        const code = this.propertyCodeFilter?.toLowerCase();
        const name = this.nameSearchKey?.toLowerCase();

        this.filteredHotels = this.allHotels.filter(h => {
            if (country && h.Country_Code__c !== country) return false;
            if (brand && h.Brand__c !== brand) return false;
            if (code && !(h.Hotel_Id__c || '').toLowerCase().includes(code)) return false;
            if (name && !(h.Name || '').toLowerCase().includes(name)) return false;
            return true;
        });
    }

    handleRowSelection(event) {
        const selectedRows = event.detail.selectedRows || [];
        const selectedIdsOnPage = new Set(selectedRows.map(r => r.Id));
        const newSet = new Set(this.selectedPropertyIds);

        this.filteredHotels.forEach(row => {
            if (selectedIdsOnPage.has(row.Id)) newSet.add(row.Id);
            else newSet.delete(row.Id);
        });

        this.selectedPropertyIds = newSet;
        this.selectedRowsData = Array.from(newSet);
    }

    async handleSave() {
        if (this.showHotelSelector && this.selectedPropertyIds.size === 0) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Validation Error',
                message: 'Please select at least one hotel when the scope is "Selected hotels".',
                variant: 'error'
            }));
            return; 
        }
        this.isSaving = true;
        const propertyIds = this.showHotelSelector ? Array.from(this.selectedPropertyIds) : [];
        try {
            await saveVoucherHotelScope({
                voucherDefinitionId: this._recordId,
                scope: this.scopeValue,
                propertyIds: propertyIds
            });
            this.dispatchEvent(new CustomEvent('close'));
        } catch (e) {
            this.showError(e);
        } finally {
            this.isSaving = false;
        }
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('close'));
    }

    showError(error) {
        const msg = error?.body?.message || error?.message || 'An unexpected error occurred.';
        this.dispatchEvent(new ShowToastEvent({
            title: 'Error',
            message: msg,
            variant: 'error'
        }));
    }
}
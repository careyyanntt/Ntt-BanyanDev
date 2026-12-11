import { LightningElement, track } from 'lwc';
import getInitData from '@salesforce/apex/HotelSelectorController.getInitData';

export default class HotelSelector extends LightningElement {
    @track options = [];
    @track selectedHotelId;
    @track searchTerm = '';
    @track isOpen = false;
    canSelect = false;
    isLoaded = false;

    _documentClickHandler;

    connectedCallback() {
        getInitData().then(data => {
            this.canSelect = data.canSelect;
            this.options = data.options || [];
            const urlParams = new URLSearchParams(window.location.search);
            this.selectedHotelId = urlParams.get('hotelId') || data.defaultHotelId;

            // Show the selected property label in the search input by default
            const match = this.options.find(o => o.value === this.selectedHotelId);
            this.searchTerm = match ? match.label : '';

            this.isLoaded = true;
            this.publishHotel();
        }).catch(error => {
            console.error('Error fetching init data', error);
            // Always end loading so the user is not stuck on a spinner / empty area
            this.isLoaded = true;
        });

        // Close the dropdown when clicking outside of it
        this._documentClickHandler = this.handleDocumentClick.bind(this);
        document.addEventListener('click', this._documentClickHandler);
    }

    disconnectedCallback() {
        if (this._documentClickHandler) {
            document.removeEventListener('click', this._documentClickHandler);
        }
    }

    /** Only render the searchable dropdown when the user is allowed to pick AND there is more than one option. */
    get isSearchable() {
        return this.canSelect && this.options.length > 1;
    }

    get currentHotelLabel() {
        const match = this.options.find(o => o.value === this.selectedHotelId);
        return match ? match.label : (this.selectedHotelId || '');
    }

    get comboboxClass() {
        return 'slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click' +
               (this.isOpen ? ' slds-is-open' : '');
    }

    get dropdownIcon() {
        return this.isOpen ? 'utility:chevronup' : 'utility:chevrondown';
    }

    get filteredOptions() {
        const lowerTerm = (this.searchTerm || '').trim().toLowerCase();
        const selectedLabel = this.currentHotelLabel.toLowerCase();

        // Only filter when the user is actively searching (searchTerm differs from the selected label)
        let filtered = this.options;
        if (lowerTerm && lowerTerm !== selectedLabel) {
            filtered = this.options.filter(o =>
                (o.label || '').toLowerCase().includes(lowerTerm) ||
                (o.value || '').toLowerCase().includes(lowerTerm)
            );
        }

        return filtered.map(o => {
            const isSelected = o.value === this.selectedHotelId;
            return {
                ...o,
                isSelected,
                className: 'slds-media slds-listbox__option slds-media_center slds-listbox__option_plain' +
                           (isSelected ? ' slds-is-selected' : '')
            };
        });
    }

    get hasFilteredOptions() {
        return this.filteredOptions.length > 0;
    }

    handleFocus(event) {
        this.isOpen = true;
        // Select the existing text so the user can type over it immediately
        try {
            event.target.select();
        } catch (e) {
            // ignore - some browsers may not support select() on every input type
        }
    }

    handleSearchInput(event) {
        this.searchTerm = event.target.value;
        this.isOpen = true;
    }

    handleKeyDown(event) {
        if (event.key === 'Escape') {
            this.isOpen = false;
            // Restore display of the currently selected property
            this.searchTerm = this.currentHotelLabel;
        }
    }

    handleOptionClick(event) {
        this.selectOption(event.currentTarget.dataset.value);
    }

    handleOptionKeyDown(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.selectOption(event.currentTarget.dataset.value);
        }
    }

    selectOption(value) {
        this.selectedHotelId = value;
        const match = this.options.find(o => o.value === value);
        this.searchTerm = match ? match.label : value;
        this.isOpen = false;
        this.publishHotel();
    }

    handleDocumentClick(event) {
        if (!this.isOpen) return;
        const container = this.template.querySelector('.slds-combobox_container');
        if (container && !container.contains(event.target)) {
            this.isOpen = false;
            this.searchTerm = this.currentHotelLabel;
        }
    }

    publishHotel() {
        const url = new URL(window.location.href);
        url.searchParams.set('hotelId', this.selectedHotelId);
        window.history.pushState({}, '', url);

        const hotelEvent = new CustomEvent('hotelchange', {
            detail: { selectedHotelId: this.selectedHotelId },
            bubbles: true,
            composed: true
        });
        window.dispatchEvent(hotelEvent);
    }
}
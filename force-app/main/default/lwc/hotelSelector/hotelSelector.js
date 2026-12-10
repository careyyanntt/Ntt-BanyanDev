import { LightningElement } from 'lwc';
import getInitData from '@salesforce/apex/HotelSelectorController.getInitData';

export default class HotelSelector extends LightningElement {
    options = [];
    selectedHotelId;
    canSelect = false;
    isLoaded = false;

    get isDisabled() {
        return !this.canSelect;
    }

    connectedCallback() {
        getInitData().then(data => {
            this.canSelect = data.canSelect;
            this.options = data.options;
            const urlParams = new URLSearchParams(window.location.search);
            this.selectedHotelId = urlParams.get('hotelId') || data.defaultHotelId;
            
            this.isLoaded = true;
            this.publishHotel();
        }).catch(error => {
            console.error('Error fetching init data', error);
        });
    }

    handleChange(event) {
        this.selectedHotelId = event.detail.value;
        this.publishHotel();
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
import { LightningElement, api, track } from 'lwc';
import getRegionFilters from '@salesforce/apex/ChartController.getRegionFilters';
import getData from '@salesforce/apex/ChartController.getEnrollmentByPropertyMTD';

export default class ChartEnrollmentByProperty extends LightningElement {
    @api NoOfRowDisplay;
    @api chartLabel = 'Top 5 Properties for Member Enrolment MTD';
    @api isLoaded = false;
    
    @track enrollmentbyPropertyMTD = [];
    @track regionOptions = [];
    @track selectedRegion = 'All';
    @track isRegionDisabled = true;
    
    currentHotelId = null;

    columns = [
        { label: 'Hotel Name', fieldName: 'hotelName' },
        { label: 'Number of Enrol this month', fieldName: 'total', type: 'number' },
    ];

    connectedCallback() {
        if(this.NoOfRowDisplay == undefined){
            this.NoOfRowDisplay = 5;
        }
        this.chartLabel = 'Top '+this.NoOfRowDisplay+' Properties for Member Enrolment MTD';

        this.boundHandleHotelChange = this.handleHotelChange.bind(this);
        window.addEventListener('hotelchange', this.boundHandleHotelChange);
        this.boundHandlePopState = this.handlePopState.bind(this);
        window.addEventListener('popstate', this.boundHandlePopState);

        this.initFiltersAndData();
    }

    disconnectedCallback() {
        window.removeEventListener('hotelchange', this.boundHandleHotelChange);
        window.removeEventListener('popstate', this.boundHandlePopState);
    }

    handleHotelChange(event) {
        if (this.currentHotelId !== event.detail.selectedHotelId) {
            this.currentHotelId = event.detail.selectedHotelId;
            this.initFiltersAndData(); 
        }
    }

    handlePopState() {
        const urlParams = new URLSearchParams(window.location.search);
        const urlHotelId = urlParams.get('hotelId');
        if (urlHotelId && this.currentHotelId !== urlHotelId) {
            this.currentHotelId = urlHotelId;
            this.initFiltersAndData();
        }
    }

    initFiltersAndData() {
        this.isLoaded = false;
        getRegionFilters({ passedHotelId: this.currentHotelId })
            .then(filterData => {
                this.regionOptions = filterData.options;
                this.selectedRegion = filterData.defaultRegion; 
                this.isRegionDisabled = !filterData.isAdmin;
                this.loadData();
            })
            .catch(error => {
                console.error('Error fetching region filters', error);
                this.isLoaded = true;
            });
    }

    handleRegionChange(event) {
        this.selectedRegion = event.detail.value;
        this.loadData();
    }

    loadData() {
        this.isLoaded = false;
        getData({
            row_limit: this.NoOfRowDisplay,
            region: this.selectedRegion,
            passedHotelId: this.currentHotelId
        }).then(result => {
            this.enrollmentbyPropertyMTD = result.map(each_row => {
                return {
                    ...each_row,
                    hotelName: each_row.hotelName || 'No Specific'
                };
            });
            this.isLoaded = true;
        }).catch(error => {
            console.error('Error fetching data', error);
            this.isLoaded = true;
        });
    }
}
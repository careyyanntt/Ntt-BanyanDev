import { LightningElement, api } from 'lwc';
import getGuestReservationToday from '@salesforce/apex/EmployeeWidgetController.getAllGuestArrivalToday';
import getMemberReservationToday from '@salesforce/apex/EmployeeWidgetController.getAllMemberArrivalToday';
import getSignUpMTD from '@salesforce/apex/EmployeeWidgetController.getPropertySignupMTD';
import getSignUpYTD from '@salesforce/apex/EmployeeWidgetController.getPropertySignupYTD';
import getEnrollmentOppMTD from '@salesforce/apex/EmployeeWidgetController.getEnrollmentOppMTD';
import getEnrollmentConversionRate from '@salesforce/apex/EmployeeWidgetController.getEnrollmentConversionRate';
import getEnrollmentTargetAchievement from '@salesforce/apex/EmployeeWidgetController.getEnrollmentTargetAchievement';

export default class HomeWidgetDashboard extends LightningElement {
    @api reportName;
    @api isLoaded;
    @api reportValue;
    currentHotelId = null;

    connectedCallback() {
        this.isLoaded = false; 

        this.boundHandleHotelChange = this.handleHotelChange.bind(this);
        window.addEventListener('hotelchange', this.boundHandleHotelChange);
        
        this.boundHandlePopState = this.handlePopState.bind(this);
        window.addEventListener('popstate', this.boundHandlePopState);

        this.loadData();
    }

    disconnectedCallback() {
        window.removeEventListener('hotelchange', this.boundHandleHotelChange);
        window.removeEventListener('popstate', this.boundHandlePopState);
    }

    handleHotelChange(event) {
        this.updateIdAndReload(event.detail.selectedHotelId);
    }

    handlePopState() {
        const urlParams = new URLSearchParams(window.location.search);
        const urlHotelId = urlParams.get('hotelId');
        if (urlHotelId) {
            this.updateIdAndReload(urlHotelId);
        }
    }

    get isPercent() {
        return this.reportName === 'EnrollmentTargetAchievement' || 
               this.reportName === 'EnrollmentConversionRate';
    }

    get progressValue() {
        if(!this.reportValue || this.reportValue.value == null) return 0;
        let val = Number(this.reportValue.value);
        if (val > 100) return 100;
        if (val < 0) return 0;
        return val;
    }

    get iconInfo() {
        let icon = 'utility:info';
        let helpText = 'No description available.';
        
        switch(this.reportName) {
            case 'GuestReservationToday':
                icon = 'standard:user';
                helpText = 'Total guest arrivals scheduled for today.';
                break;
            case 'MemberReservationToday':
                icon = 'standard:member';
                helpText = 'Total member arrivals scheduled for today.';
                break;
            case 'SignUpMTD':
                icon = 'standard:groups';
                helpText = 'Total members enrolled in the current month.';
                break;
            case 'SignUpYTD':
                icon = 'standard:groups';
                helpText = 'Total members enrolled in the current year.';
                break;
            case 'EnrollmentOppMTD':
                icon = 'standard:opportunity';
                helpText = 'Total enrollment opportunities in the current month.';
                break;
            case 'EnrollmentConversionRate':
                icon = 'standard:metrics';
                helpText = 'Percentage of opportunities converted to members this month.';
                break;
            case 'EnrollmentTargetAchievement':
                icon = 'standard:goal';
                helpText = 'Percentage of the monthly enrollment target achieved.';
                break;
        }
        return { icon, helpText };
    }

    updateIdAndReload(newId) {
        if (this.currentHotelId !== newId) {
            this.currentHotelId = newId;
            this.loadData();
        }
    }

    loadData() {
        this.isLoaded = false;
        const params = { passedHotelId: this.currentHotelId };

        if(this.reportName == 'GuestReservationToday'){
            getGuestReservationToday(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'MemberReservationToday'){
            getMemberReservationToday(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'SignUpMTD'){
            getSignUpMTD(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'SignUpYTD'){
            getSignUpYTD(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'EnrollmentOppMTD'){
            getEnrollmentOppMTD(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'EnrollmentConversionRate'){
            getEnrollmentConversionRate(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }else if(this.reportName == 'EnrollmentTargetAchievement'){
            getEnrollmentTargetAchievement(params).then( result => { this.reportValue = result; this.isLoaded = true; }).catch(err => { console.error(err); this.isLoaded = true; });
        }
    }
}
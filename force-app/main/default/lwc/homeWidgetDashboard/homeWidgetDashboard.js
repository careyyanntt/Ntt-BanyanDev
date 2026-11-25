import { LightningElement,api,track } from 'lwc';
import getGuestReservationToday      from '@salesforce/apex/EmployeeWidgetController.getAllGuestArrivalToday';
import getMemberReservationToday      from '@salesforce/apex/EmployeeWidgetController.getAllMemberArrivalToday';
import getSignUpMTD      from '@salesforce/apex/EmployeeWidgetController.getPropertySignupMTD';
import getSignUpYTD      from '@salesforce/apex/EmployeeWidgetController.getPropertySignupYTD';

import { ShowToastEvent }   from 'lightning/platformShowToastEvent';
export default class HomeWidgetDashboard extends LightningElement {
    @api reportName;
    @api isLoaded;

    @api reportValue;


    connectedCallback() {
        this.isLoaded = false; 

        if(this.reportName == 'GuestReservationToday'){
            getGuestReservationToday().then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }else if(this.reportName == 'MemberReservationToday'){
            getMemberReservationToday().then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }else if(this.reportName == 'SignUpMTD'){
            getSignUpMTD().then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }else if(this.reportName == 'SignUpYTD'){
            getSignUpYTD().then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }
        
    }
}
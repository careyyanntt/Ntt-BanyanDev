import { LightningElement,api,track } from 'lwc';
import getQualifiedStay      from '@salesforce/apex/EmployeeWidgetController.getQualifyStay';
import getQualifiedSpend      from '@salesforce/apex/EmployeeWidgetController.getTotalSpend';
import getVouchers      from '@salesforce/apex/EmployeeWidgetController.getAvailableVoucher';

import { ShowToastEvent }   from 'lightning/platformShowToastEvent';
export default class HomeWidgetDashboard extends LightningElement {
    @api reportName;
    @api isLoaded;
    @api recordId;

    @api reportValue;


    connectedCallback() {
        this.isLoaded = false; 

        if(this.reportName == 'QualifiedStay'){
            getQualifiedStay({accountId:this.recordId}).then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }else if(this.reportName == 'QualifiedSpend'){
            getQualifiedSpend({accountId:this.recordId}).then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }else if(this.reportName == 'AvailableVoucher'){
            getVouchers({accountId:this.recordId}).then( result => {
                this.reportValue = result;
                this.isLoaded = true;
            });
        }
        
    }
}
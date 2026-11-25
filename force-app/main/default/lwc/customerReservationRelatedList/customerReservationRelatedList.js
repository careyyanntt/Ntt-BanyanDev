import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import getReservationsForAccount from '@salesforce/apex/CustomerReservationRelatedListController.getReservationByAccountId';

export default class CaseList extends LightningElement {
    @api recordId; // Automatically populated on record pages
    reservations;
    numberOfReservation;
    title = '';
    error;
    
    @wire(CurrentPageReference)
    currentPageReference;



    connectedCallback() {
        // console.log('URL recordId:', this.recordId);
    }

    columns = [
        {
            label: 'Reservation ID',
            fieldName: 'NameUrl',
            type: 'url',
            typeAttributes: { label: { fieldName: 'combinedKey__c' }, target: '_self' }
        },
        { label: 'First Name',  fieldName: 'Guest_First_Name__c' },
        { label: 'Last Name',   fieldName: 'Guest_Last_Name__c' },
        { label: 'Property Name',   fieldName: 'Property.Name' },
        { label: 'Arrival Date', fieldName: 'Arrival_Date__c',type: 'date' },
        { label: 'Departure Date', fieldName: 'Departure_Date__c ',type: 'date' },
        { label: 'No. Of Night(s)',   fieldName: 'NoOfNights__c' ,type:"number" },
        { label: 'Total Spend (USD)',   fieldName: 'Total__c ' ,type:"number" },
        { label: 'Reservation Status', fieldName: 'Reservation_Status__c'  },
        { label: 'Qualified Stay',   fieldName: 'IsQualifiedStay__c' ,type:"boolean" },

    ];

    @wire(getReservationsForAccount, { accountId: '$recordId' })
    wiredCases({ error, data }) {
        if (data) {
            this.reservations = data.map( record => ({
                ...record,
                NameUrl : `/${record.Id}`
            }));

            this.numberOfReservation = data.length;
            this.title = 'Related Reservation ('+this.numberOfReservation+')';
            this.error = undefined;
        } else if (error) {
            this.error = error.body.message;
            this.reservations = undefined;
        }
    }
}
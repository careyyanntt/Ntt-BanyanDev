import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import getCasesForReservation from '@salesforce/apex/CustomerCaseRelatedListController.getCaseByReservationId';

export default class CaseList extends LightningElement {
    @api recordId; // Automatically populated on record pages
    cases;
    numberOfCases;
    title = '';
    error;
    
    @wire(CurrentPageReference)
    currentPageReference;



    connectedCallback() {
        // console.log('URL recordId:', this.recordId);
    }

    columns = [
        {
            label: 'Case Number',
            fieldName: 'NameUrl',
            type: 'url',
            typeAttributes: { label: { fieldName: 'CaseNumber' }, target: '_self' }
        },
        { label: 'Subject', fieldName: 'Subject' },
        { label: 'Status', fieldName: 'Status' },
        { label: 'Priority', fieldName: 'Priority' },
        { label: 'Created Date', fieldName: 'CreatedDate', type: 'date' }
    ];

    @wire(getCasesForReservation, { reservationId: '$recordId' })
    wiredCases({ error, data }) {
        if (data) {
            this.cases = data.map( record => ({
                ...record,
                NameUrl : `/${record.Id}`
            }));

            this.numberOfCases = data.length;
            this.title = 'Related Cases ('+this.numberOfCases+')';
            this.error = undefined;
        } else if (error) {
            this.error = error.body.message;
            this.cases = undefined;
        }
    }
}
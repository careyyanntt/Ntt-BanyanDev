import { LightningElement, api, track } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import getData from '@salesforce/apex/ChartController.getEnrollmentByPropertyMTD';

import CHART_JS from '@salesforce/resourceUrl/chartJS'; 

export default class ChartEnrollmentByProperty extends LightningElement {
    @api NoOfRowDisplay;
    @api enrollmentbyPropertyMTD;
    @api chartLabel = 'Top 5 Properties for Member Enrolment MTD';
    @api isLoaded = false;

    columns = [
        { label: 'Hotel Name', fieldName: 'hotelName' },
        { label: 'Number of Enrol this month', fieldName: 'total', type: 'number' },
    ];

    connectedCallback() {
        if(this.NoOfRowDisplay == undefined){
            this.NoOfRowDisplay = 5;
        }
        // console.log('NoOfRowDisplay ',this.NoOfRowDisplay);
        this.chartLabel = 'Top '+this.NoOfRowDisplay+' Properties for Member Enrolment MTD';
        getData({'row_limit':this.NoOfRowDisplay}).then( result =>{
            // console.log('data result ',result);
            result.forEach( each_row => {
                if(each_row.hotelName == undefined) each_row.hotelName = 'No Specific';  
            } );
            this.enrollmentbyPropertyMTD = result;

            this.isLoaded = true;
            // this.initializeChart();
        });
    }
    initializeChart() {
        let propertyLabel = [];
        let propertyValue = [];
        this.enrollmentbyPropertyMTD.forEach( each =>{
            propertyLabel.push(each.hotelName);
            propertyValue.push(each.total);
        })

        const ctx = this.template.querySelector('canvas').getContext('2d');
        this.chart = new Chart(ctx, {
            type: 'bar', // Define chart type (bar, line, pie, etc.)
            data: {
                labels: propertyLabel,
                datasets: [
                    {
                        label: 'Number of enrolment ',
                        data: propertyValue,
                        backgroundColor: 'rgba(75, 192, 192, 0.2)',
                        borderColor: 'rgba(75, 192, 192, 1)',
                        borderWidth: 1
                    }
                ]
            },
            options: {
                responsive: true,
                indexAxis: 'y',
                scales: {
                    x: {
                        beginAtZero: true
                    }
                }
            }
        });
    }
    
}
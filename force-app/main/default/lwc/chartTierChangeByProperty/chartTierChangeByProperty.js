import { LightningElement } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import getTierChangeByProperty from '@salesforce/apex/ChartController.getTierChangeByProperty';

import CHART_JS from '@salesforce/resourceUrl/chartJS'; 

export default class ChartEnrollmentByProperty extends LightningElement {
    chart;
    data;
    connectedCallback() {
            Promise.all([
                loadScript(this, CHART_JS),
                getTierChangeByProperty()
            ])
            .then( results => {
                this.data = results[1];
                if(this.data) this.initializeChart();
            })
            .catch(error => {
                console.error('Error loading library:', error);
            });
    }
    initializeChart() {
        const ctx = this.template.querySelector('canvas').getContext('2d');
        this.chart = new Chart(ctx, {
            type: 'bar', // Define chart type (bar, line, pie, etc.)
            data: {
                labels: ['January', 'February', 'March', 'April', 'May','June','July','August','September','October','November','December'],
                datasets: [
                    {
                        label: 'Number of tier change '+this.data.lastYear,
                        data: this.data.lastYearCount,
                        backgroundColor: 'rgba(75, 192, 192, 0.2)',
                        borderColor: 'rgba(75, 192, 192, 1)',
                        borderWidth: 1
                    },
                    {
                        label: 'Number of tier change '+this.data.thisYear,
                        data: this.data.thisYearCount,
                        backgroundColor: 'rgba(224, 200, 22, 0.34)',
                        borderColor: 'rgba(225, 207, 45, 1)',
                        borderWidth: 1
                    }
                ]
            },
            options: {
                responsive: true,
                scales: {
                    y: {
                        beginAtZero: true
                    }
                }
            }
        });
    }
}
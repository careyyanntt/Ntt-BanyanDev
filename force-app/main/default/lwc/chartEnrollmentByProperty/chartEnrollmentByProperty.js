import { LightningElement } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import getEnrollmentByProperty from '@salesforce/apex/ChartController.getEnrollmentByProperty';
import CHART_JS from '@salesforce/resourceUrl/chartJS'; 

export default class ChartEnrollmentByProperty extends LightningElement {
    chart;
    data;
    chartLoaded = false;      
    currentHotelId = null;    

    connectedCallback() {
        this.boundHandleHotelChange = this.handleHotelChange.bind(this);
        window.addEventListener('hotelchange', this.boundHandleHotelChange);
        
        this.boundHandlePopState = this.handlePopState.bind(this);
        window.addEventListener('popstate', this.boundHandlePopState);

        this.loadChartLibrary();
        this.loadChartData();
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

    updateIdAndReload(newId) {
        if (this.currentHotelId !== newId) {
            this.currentHotelId = newId;
            this.loadChartData();
        }
    }

    loadChartLibrary() {
        loadScript(this, CHART_JS)
            .then(() => {
                this.chartLoaded = true;
                if (this.data) { this.initializeChart(); }
            })
            .catch(error => { console.error('Chart.js error:', error); });
    }
    
    loadChartData() {
        getEnrollmentByProperty({ passedHotelId: this.currentHotelId })
            .then(results => {
                this.data = results;
                if (this.data && this.chartLoaded) { this.initializeChart(); }
            })
            .catch(error => console.error('Apex error:', error));
    }
    
    initializeChart() {
        if (this.chart) {
            this.chart.destroy();
            this.chart = null;
        }
        const ctx = this.template.querySelector('canvas').getContext('2d');
        if (!ctx) return;

        const labels = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
        const datasets = [
            {
                type: 'bar',
                label: 'Number of enrolment ' + this.data.lastYear,
                data: this.data.lastYearCount,
                backgroundColor: 'rgba(75, 192, 192, 0.2)',
                borderColor: 'rgba(75, 192, 192, 1)',
                borderWidth: 1
            },
            {
                type: 'bar',
                label: 'Number of enrolment ' + this.data.thisYear,
                data: this.data.thisYearCount,
                backgroundColor: 'rgba(224, 200, 22, 0.34)',
                borderColor: 'rgba(225, 207, 45, 1)',
                borderWidth: 1
            }
        ];

        if (this.data.monthlyTarget != null) {
            datasets.push({
                type: 'line',
                label: `Monthly Target ${this.data.thisYear} (${this.data.monthlyTarget}/month)`,
                data: labels.map(() => this.data.monthlyTarget),
                borderColor: 'rgba(220, 53, 69, 1)',  
                backgroundColor: 'rgba(220, 53, 69, 0.1)',
                borderWidth: 2,
                borderDash: [8, 4],
                pointRadius: 0,        
                pointHoverRadius: 4,
                fill: false,
                tension: 0
            });
        }

        this.chart = new Chart(ctx, {
            type: 'bar',                       
            data: { labels, datasets },
            options: {
                responsive: true,
                scales: { y: { beginAtZero: true } }
            }
        });
    }
}
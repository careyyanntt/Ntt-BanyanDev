import { LightningElement, track } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import getDashboardData from '@salesforce/apex/ChartController.getVoucherDashboardData';
import CHART_JS from '@salesforce/resourceUrl/chartJS';

export default class VoucherRedemptionDashboard extends LightningElement {
    @track startDate;
    @track endDate;
    @track isLoaded = false;
    @track perkTableData = [];
    
    currentHotelId = null;
    categoryChart;
    dailyChart;
    chartLoaded = false;
    isDataReady = false; 

    columns = [
        { label: 'Voucher Name', fieldName: 'perkName', type: 'text', initialWidth: 200 },
        { label: 'Issued', fieldName: 'issued', type: 'number' },
        { label: 'Redeemed', fieldName: 'redeemed', type: 'number' },
        { label: 'Expired', fieldName: 'expired', type: 'number' },
        { label: 'Cancelled', fieldName: 'cancelled', type: 'number' },
        { label: 'Total', fieldName: 'total', type: 'number' } //, cellAttributes: { alignment: 'right' } 
    ];

    connectedCallback() {
        const today = new Date();
        const firstDay = new Date(today.getFullYear(), today.getMonth(), 1);
        
        this.startDate = this.formatLocalDate(firstDay);
        this.endDate = this.formatLocalDate(today);

        this.boundHandleHotelChange = this.handleHotelChange.bind(this);
        window.addEventListener('hotelchange', this.boundHandleHotelChange);
        this.boundHandlePopState = this.handlePopState.bind(this);
        window.addEventListener('popstate', this.boundHandlePopState);

        this.loadChartLibrary();
        this.loadData();
    }

    formatLocalDate(date) {
        const yyyy = date.getFullYear();
        const mm = String(date.getMonth() + 1).padStart(2, '0'); 
        const dd = String(date.getDate()).padStart(2, '0');
        return `${yyyy}-${mm}-${dd}`;
    }

    disconnectedCallback() {
        window.removeEventListener('hotelchange', this.boundHandleHotelChange);
        window.removeEventListener('popstate', this.boundHandlePopState);
    }

    handleHotelChange(event) {
        if (this.currentHotelId !== event.detail.selectedHotelId) {
            this.currentHotelId = event.detail.selectedHotelId;
            this.loadData();
        }
    }

    handlePopState() {
        const urlParams = new URLSearchParams(window.location.search);
        const urlHotelId = urlParams.get('hotelId');
        if (urlHotelId && this.currentHotelId !== urlHotelId) {
            this.currentHotelId = urlHotelId;
            this.loadData();
        }
    }

    loadChartLibrary() {
        loadScript(this, CHART_JS)
            .then(() => {
                this.chartLoaded = true;
                if (this.isDataReady) {
                    this.tryRenderCharts();
                }
            })
            .catch(error => console.error('Chart.js Error:', error));
    }

    handleDateChange(event) {
        const field = event.target.name;
        if (field === 'startDate') this.startDate = event.target.value;
        if (field === 'endDate') this.endDate = event.target.value;
        this.loadData();
    }

    loadData() {
        this.isLoaded = false;
        this.isDataReady = false;

        getDashboardData({
            passedHotelId: this.currentHotelId,
            startDate: this.startDate,
            endDate: this.endDate
        }).then(result => {
            const plainResult = JSON.parse(JSON.stringify(result));
            
            this.data = plainResult;
            
            this.perkTableData = plainResult.instantPerkData || [];
            
            this.isLoaded = true;
            this.isDataReady = true;
            
            this.tryRenderCharts();

        }).catch(error => {
            console.error('Error fetching data:', error.body ? error.body.message : error);
            this.isLoaded = true;
        });
    }

    tryRenderCharts() {
        if (!this.chartLoaded || !this.isDataReady) return;

        setTimeout(() => {
            try {
                this.renderCharts();
            } catch (e) {
                console.error('Error rendering charts:', e);
            }
        }, 100);
    }

    renderCharts() {
        if (!this.data || !this.data.categoryData) return;

        if (this.categoryChart) this.categoryChart.destroy();
        if (this.dailyChart) this.dailyChart.destroy();

        const categoryCanvas = this.template.querySelector('.categoryChartCanvas');
        if (categoryCanvas) {
            const categoryCtx = categoryCanvas.getContext('2d');
            const categoryLabels = this.data.categoryData.map(item => item.category || 'Unknown');
            const categoryValues = this.data.categoryData.map(item => item.total || 0);

            this.categoryChart = new Chart(categoryCtx, {
                type: 'bar',
                data: {
                    labels: categoryLabels,
                    datasets: [{
                        label: 'Redeemed Vouchers',
                        data: categoryValues,
                        backgroundColor: 'rgba(54, 162, 235, 0.6)',
                        borderColor: 'rgba(54, 162, 235, 1)',
                        borderWidth: 1
                    }]
                },
                options: { responsive: true, maintainAspectRatio: false, scales: { y: { beginAtZero: true, ticks: { precision: 0 } } } }
            });
        }

        const dailyCanvas = this.template.querySelector('.dailyChartCanvas');
        if (dailyCanvas) {
            const dailyCtx = dailyCanvas.getContext('2d');
            const dailyLabels = this.data.dailyData.map(item => item.redeemDay || '');
            const dailyValues = this.data.dailyData.map(item => item.total || 0);

            this.dailyChart = new Chart(dailyCtx, {
                type: 'line',
                data: {
                    labels: dailyLabels,
                    datasets: [{
                        label: 'Daily Redemptions',
                        data: dailyValues,
                        backgroundColor: 'rgba(75, 192, 192, 0.2)',
                        borderColor: 'rgba(75, 192, 192, 1)',
                        borderWidth: 2,
                        fill: true,
                        tension: 0.3
                    }]
                },
                options: { responsive: true, maintainAspectRatio: false, scales: { y: { beginAtZero: true, ticks: { precision: 0 } } } }
            });
        }
    }
}
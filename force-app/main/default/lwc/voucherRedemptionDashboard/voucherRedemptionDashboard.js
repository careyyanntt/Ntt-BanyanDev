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
        { label: 'Total', fieldName: 'total', type: 'number' }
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

        // ===== Category chart (unchanged) =====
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

        // ===== Daily chart: every date in [startDate, endDate], zero-filled =====
        const dailyCanvas = this.template.querySelector('.dailyChartCanvas');
        if (dailyCanvas) {
            const dailyCtx = dailyCanvas.getContext('2d');

            const { labels: dailyLabels, values: dailyValues } = this.buildDailySeries();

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
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    scales: {
                        y: { beginAtZero: true, ticks: { precision: 0 } },
                        x: {
                            ticks: {
                                // Every date has a data point; skip labels when there are too many
                                // to keep the axis readable (data points remain intact).
                                autoSkip: true,
                                maxTicksLimit: 15,
                                maxRotation: 45,
                                minRotation: 0,
                                font: { size: 11 }
                            }
                        }
                    }
                }
            });
        }
    }

    /**
     * Builds a labels/values pair covering every day in [startDate, endDate].
     * Days without redemptions get 0. When startDate or endDate is missing,
     * falls back to whatever Apex returned so the chart is not left empty.
     */
    buildDailySeries() {
        const rawDaily = this.data.dailyData || [];

        // Fallback: no explicit range -> use whatever Apex returned as-is
        if (!this.startDate || !this.endDate) {
            return {
                labels: rawDaily.map(item => this.normalizeDateKey(item.redeemDay)),
                values: rawDaily.map(item => item.total || 0)
            };
        }

        // dateKey -> total
        const dailyMap = {};
        rawDaily.forEach(item => {
            const key = this.normalizeDateKey(item.redeemDay);
            if (key) {
                dailyMap[key] = (dailyMap[key] || 0) + (item.total || 0);
            }
        });

        const labels = [];
        const values = [];

        const start = this.parseLocalDate(this.startDate);
        const end = this.parseLocalDate(this.endDate);
        if (!start || !end || start > end) {
            // Invalid range -> fallback
            return {
                labels: rawDaily.map(item => this.normalizeDateKey(item.redeemDay)),
                values: rawDaily.map(item => item.total || 0)
            };
        }

        const cursor = new Date(start.getTime());
        const MAX_DAYS = 731; // safety cap (2 years)
        let guard = 0;
        while (cursor <= end && guard < MAX_DAYS) {
            const key = this.formatLocalDate(cursor);
            labels.push(key);
            values.push(dailyMap[key] || 0);
            cursor.setDate(cursor.getDate() + 1);
            guard++;
        }

        return { labels, values };
    }

    /**
     * Apex `DAY_ONLY(convertTimezone(...))` comes back as either "YYYY-MM-DD"
     * or "YYYY-MM-DDT00:00:00.000Z" depending on serialization. Keep only the
     * date part so it lines up with formatLocalDate().
     */
    normalizeDateKey(value) {
        if (!value) return null;
        const str = String(value);
        return str.length >= 10 ? str.substring(0, 10) : str;
    }

    /**
     * Parses "YYYY-MM-DD" as a *local* date (not UTC) so day arithmetic does
     * not shift by one day in negative-offset timezones.
     */
    parseLocalDate(str) {
        if (!str) return null;
        const parts = String(str).split('-');
        if (parts.length !== 3) return null;
        const y = Number(parts[0]);
        const m = Number(parts[1]) - 1;
        const d = Number(parts[2]);
        if (isNaN(y) || isNaN(m) || isNaN(d)) return null;
        return new Date(y, m, d);
    }
}
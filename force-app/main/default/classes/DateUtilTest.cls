@isTest
public class DateUtilTest {

    @isTest
    static void testToDateFormat_StandardDate() {
        // Test with a standard date
        Date testDate = Date.newInstance(2024, 3, 15);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-03-15', result, 'Should format date as YYYY-MM-DD');
    }

    @isTest
    static void testToDateFormat_SingleDigitMonth() {
        // Test with single digit month (January)
        Date testDate = Date.newInstance(2024, 1, 25);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-01-25', result, 'Should pad single digit month with zero');
    }

    @isTest
    static void testToDateFormat_SingleDigitDay() {
        // Test with single digit day
        Date testDate = Date.newInstance(2024, 12, 5);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-12-05', result, 'Should pad single digit day with zero');
    }

    @isTest
    static void testToDateFormat_SingleDigitMonthAndDay() {
        // Test with both single digit month and day
        Date testDate = Date.newInstance(2024, 1, 1);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-01-01', result, 'Should pad both month and day with zeros');
    }

    @isTest
    static void testToDateFormat_LeapYearDate() {
        // Test with leap year date (Feb 29)
        Date testDate = Date.newInstance(2024, 2, 29);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-02-29', result, 'Should correctly format leap year date');
    }

    @isTest
    static void testToDateFormat_EndOfYear() {
        // Test with end of year date
        Date testDate = Date.newInstance(2024, 12, 31);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-12-31', result, 'Should correctly format end of year date');
    }

    @isTest
    static void testToDateFormat_StartOfYear() {
        // Test with start of year date
        Date testDate = Date.newInstance(2025, 1, 1);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2025-01-01', result, 'Should correctly format start of year date');
    }

    @isTest
    static void testToDateFormat_DoubleDigitMonthAndDay() {
        // Test with double digit month and day
        Date testDate = Date.newInstance(2024, 11, 22);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2024-11-22', result, 'Should correctly format date with double digit month and day');
    }

    @isTest
    static void testToDateFormat_HistoricalDate() {
        // Test with a historical date
        Date testDate = Date.newInstance(2000, 6, 15);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2000-06-15', result, 'Should correctly format historical date');
    }

    @isTest
    static void testToDateFormat_FutureDate() {
        // Test with a future date
        Date testDate = Date.newInstance(2030, 9, 8);
        String result = DateUtil.toDateFormat(testDate);
        System.assertEquals('2030-09-08', result, 'Should correctly format future date');
    }
    @isTest
    static void testToDateTimeFormat_FutureDate() {
        // Test with a future date
        Date testDate = Date.newInstance(2030, 9, 8);
        String result = DateUtil.toDateTimeFormat(testDate);
        System.assertEquals('2030-09-08T00:00:00+08:00', result, 'Should correctly format future date');

    }

    @isTest
    static void testToDateFormat_Today() {
        // Test with today's date
        Date today = Date.today();
        String result = DateUtil.toDateFormat(today);

        // Verify format is YYYY-MM-DD
        System.assert(result.contains('-'), 'Result should contain dashes');
        System.assertEquals(10, result.length(), 'Result should be 10 characters long (YYYY-MM-DD)');

        // Verify the result matches expected format
        String expectedYear = String.valueOf(today.year());
        String expectedMonth = StringUtil.leftPadZeros(String.valueOf(today.month()), 2);
        String expectedDay = StringUtil.leftPadZeros(String.valueOf(today.day()), 2);
        String expected = expectedYear + '-' + expectedMonth + '-' + expectedDay;

        System.assertEquals(expected, result, 'Should correctly format today\'s date');
    }
}
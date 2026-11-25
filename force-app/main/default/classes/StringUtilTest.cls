@isTest
public class StringUtilTest {

    @isTest
    static void testLeftPad_WithNormalString() {
        // Test padding a normal string
        String result = StringUtil.leftPad('123', 5, '0');
        System.assertEquals('00123', result, 'Should pad with two zeros');
    }

    @isTest
    static void testLeftPad_WithNullString() {
        // Test padding a null string
        String result = StringUtil.leftPad(null, 5, '0');
        System.assertEquals('00000', result, 'Should treat null as empty string and pad with five zeros');
    }

    @isTest
    static void testLeftPad_WithEmptyString() {
        // Test padding an empty string
        String result = StringUtil.leftPad('', 3, 'x');
        System.assertEquals('xxx', result, 'Should pad empty string with three x characters');
    }

    @isTest
    static void testLeftPad_StringLongerThanTotalLength() {
        // Test when string is already longer than desired length
        String result = StringUtil.leftPad('12345', 3, '0');
        System.assertEquals('12345', result, 'Should return original string when already longer than total length');
    }

    @isTest
    static void testLeftPad_StringEqualToTotalLength() {
        // Test when string is exactly the desired length
        String result = StringUtil.leftPad('123', 3, '0');
        System.assertEquals('123', result, 'Should return original string when equal to total length');
    }

    @isTest
    static void testLeftPad_WithSpecialCharacters() {
        // Test padding with special characters
        String result = StringUtil.leftPad('test', 8, '*');
        System.assertEquals('****test', result, 'Should pad with asterisk characters');
    }

    @isTest
    static void testLeftPadZeros_WithNormalString() {
        // Test left padding with zeros using convenience method
        String result = StringUtil.leftPadZeros('42', 5);
        System.assertEquals('00042', result, 'Should pad with three zeros');
    }

    @isTest
    static void testLeftPadZeros_WithNullString() {
        // Test left padding zeros with null input
        String result = StringUtil.leftPadZeros(null, 4);
        System.assertEquals('0000', result, 'Should pad null string with four zeros');
    }

    @isTest
    static void testLeftPadZeros_WithSingleDigit() {
        // Test padding a single digit
        String result = StringUtil.leftPadZeros('7', 10);
        System.assertEquals('0000000007', result, 'Should pad single digit to 10 characters');
    }

    @isTest
    static void testLeftPadSpaces_WithNormalString() {
        // Test left padding with spaces using convenience method
        String result = StringUtil.leftPadSpaces('abc', 6);
        System.assertEquals('   abc', result, 'Should pad with three spaces');
    }

    @isTest
    static void testLeftPadSpaces_WithNullString() {
        // Test left padding spaces with null input
        String result = StringUtil.leftPadSpaces(null, 5);
        System.assertEquals('     ', result, 'Should pad null string with five spaces');
    }

    @isTest
    static void testLeftPadSpaces_NoSpaceNeeded() {
        // Test when no padding is needed
        String result = StringUtil.leftPadSpaces('hello', 3);
        System.assertEquals('hello', result, 'Should return original string when already longer');
    }

    @isTest
    static void testLeftPad_WithLargePadding() {
        // Test with a large padding requirement
        String result = StringUtil.leftPad('A', 50, '-');
        System.assertEquals(50, result.length(), 'Result should be 50 characters long');
        System.assert(result.startsWith('-'), 'Should start with padding character');
        System.assert(result.endsWith('A'), 'Should end with original string');
    }
}
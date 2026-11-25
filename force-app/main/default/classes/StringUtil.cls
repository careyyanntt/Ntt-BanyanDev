public class StringUtil {
      public static String leftPad(String str, Integer totalLength, String padChar) {
          if (str == null) {
              str = '';
          }

          if (str.length() >= totalLength) {
              return str;
          }

          Integer paddingNeeded = totalLength - str.length();
          String padding = padChar.repeat(paddingNeeded);

          return padding + str;
      }

      public static String leftPadZeros(String str, Integer totalLength) {
          return leftPad(str, totalLength, '0');
      }

      public static String leftPadSpaces(String str,Integer totalLength) {
          return leftPad(str, totalLength, ' ');
      }
  }
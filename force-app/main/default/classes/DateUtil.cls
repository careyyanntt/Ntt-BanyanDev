public class DateUtil {
    public static String toDateFormat(Date thisDate){
        Integer year = thisDate.year(); 
        Integer month = thisDate.month();
        Integer day = thisDate.day();
        return String.valueOf(year)+'-'+StringUtil.leftPadZeros(String.valueOf(month),2)+'-'+StringUtil.leftPadZeros(String.valueOf(day),2);
    }
    public static String toDateTimeFormat(Date thisDate){
        Integer year = thisDate.year(); 
        Integer month = thisDate.month();
        Integer day = thisDate.day();
        return String.format('{0}-{1}-{2}T{3}:{4}:{5}+08:00', 
            new List<String>{
                String.valueOf(year),
                StringUtil.leftPadZeros(String.valueOf(month),2),
                StringUtil.leftPadZeros(String.valueOf(day),2),
                '00',
                '00',
                '00'
            });
    }
}
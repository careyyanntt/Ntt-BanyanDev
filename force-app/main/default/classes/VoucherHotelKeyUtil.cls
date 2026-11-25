public class VoucherHotelKeyUtil {
    public static final String SEPARATOR = '--';
    public static String buildKey(Id propertyId, Id voucherDefinitionId) {
        if (propertyId == null || voucherDefinitionId == null) return null;
        return String.valueOf(propertyId) + SEPARATOR + String.valueOf(voucherDefinitionId);
    }
}
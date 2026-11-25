/*
 * History:
 * Date         Author               			Description
 * -----------  -------------------  			-----------------------------------------------
 * 2026-06-11:  DigitalAlchemy                  TestClass 
 *   
 *   
 */

@isTest
private class GetHotelRecommendationAPITest {

    private static final String testaccountId = '001BS00001ayCyvYAE';
    private static final String hotel_id_1 = 'ANVNLC';
    private static final String hotel_id_2 = 'ANGRCF';
    private static final Integer Display_order_1 = 1;
    private static final Integer Display_order_2 = 2;

    @isTest 
    static void testGetRecommendationHotels_Success(){
        Recommended_Hotel__c hotel1 = new Recommended_Hotel__c(
            Hotel_ID__c = hotel_id_1,
            Display_Order__c = Display_order_1
        );

        Recommended_Hotel__c hotel2 = new Recommended_Hotel__c(
            Hotel_ID__c = hotel_id_2,
            Display_Order__c = Display_order_2
        );

        insert new List<Recommended_Hotel__c>{hotel1,hotel2};

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/recommendation';
        req.httpMethod = 'GET';
        req.params.put('memberId', testaccountId);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetHotelRecommendationAPI.getHotelRecommendation();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');

        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', response.get('status'), 'status should be success');

        Map<String, Object> data = (Map<String, Object>) response.get('data');
        List<Object> recommendedHotels = (List<Object>) data.get('recommendedHotels');
        System.assertEquals(2, recommendedHotels.size(), 'should return 2 hotelIds');

        Map<String, Object> firstHotel = (Map<String, Object>) recommendedHotels[0];
        System.assertEquals(hotel_id_1, firstHotel.get('hotelId'), 'The first hotelId should be ANVNLC');
        System.assertEquals(1, firstHotel.get('display_order'), 'The display order should be 1');

        Map<String, Object> secondHotel = (Map<String, Object>) recommendedHotels[1];
        System.assertEquals(hotel_id_2, secondHotel.get('hotelId'), 'The second hotelId should be ANGRCF');
        System.assertEquals(2, secondHotel.get('display_order'), 'The display order should be 2');

    }


    @isTest 
    static void testGetRecommendedHotels_NoData() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/recommendation';
        req.httpMethod = 'GET';
        req.params.put('memberId', testaccountId);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetHotelRecommendationAPI.getHotelRecommendation();
        Test.stopTest();

        System.assertEquals(200, res.statusCode, 'statuscode should be 200');

        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('success', response.get('status'), 'status should be success');

        Map<String, Object> data = (Map<String, Object>) response.get('data');
        String hotelsStr = String.valueOf(data.get('recommendedHotels'));
        System.assertEquals('()', hotelsStr, 'should be empty array');

    }

    @isTest 
    static void testGetRecommendedHotels_MissingParameter() {
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/recommendation';
        req.httpMethod = 'GET';
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetHotelRecommendationAPI.getHotelRecommendation();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('MISSING_MEMBER_ID', error.get('code'), 'error code should be MISSING_MEMBER_ID');
    }

    @isTest 
    static void testGetRecommendedHotels_NoAccounIdFound() {

        String invalidAccountId = '00AA000000000000A';

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestURI = '/services/apexrest/v1/member/recommendation';
        req.httpMethod = 'GET';
        req.params.put('memberId', invalidAccountId);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        GetHotelRecommendationAPI.getHotelRecommendation();
        Test.stopTest();

        System.assertEquals(400, res.statusCode, 'statuscode should be 400');
        Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());
        System.assertEquals('failed', response.get('status'), 'status should be failed');
        Map<String, Object> error = (Map<String, Object>) response.get('error');
        System.assertEquals('SERVER_ERROR', error.get('code'), 'SERVER_ERROR');


    }

}
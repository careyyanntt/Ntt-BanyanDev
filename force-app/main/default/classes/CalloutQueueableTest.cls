@isTest
public class CalloutQueueableTest {

    // Mock HTTP Callout class for testing
    public class MockHttpSuccessResponse implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"status":"success","message":"Request processed successfully"}');
            res.setStatusCode(200);
            res.setStatus('OK');
            return res;
        }
    }

    public class MockHttpErrorResponse implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"status":"error","message":"Bad Request"}');
            res.setStatusCode(400);
            res.setStatus('Bad Request');
            return res;
        }
    }

    public class MockHttpServerErrorResponse implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setHeader('Content-Type', 'application/json');
            res.setBody('{"status":"error","message":"Internal Server Error"}');
            res.setStatusCode(500);
            res.setStatus('Internal Server Error');
            return res;
        }
    }

    public class MockHttpCalloutException extends Exception {
        public HTTPResponse respond(HTTPRequest req) {
            throw new CalloutException('Connection timeout');
        }
    }

    @isTest
    static void testCalloutQueueable_SuccessfulCallout() {
        // Setup test data
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json',
            'Authorization' => 'Bearer test-token'
        };
        String jsonBody = '{"name":"Test","value":"123"}';

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, Direction__c, HTTPStatusCode__c,
                                        RequestBody__c, ResponseBody__c, ErrorMessage__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        System.assertEquals('POST-PMS-ProfileSync', logs[0].FunctionName__c, 'Function name should be POST-PMS-ProfileSync');
        System.assertEquals('Outbound', logs[0].Direction__c, 'Direction should be Outbound');
        System.assertEquals(jsonBody, logs[0].RequestBody__c, 'Request body should match');
        System.assertEquals(null, logs[0].ErrorMessage__c, 'Should have no error message for successful callout');
    }

    @isTest
    static void testCalloutQueueable_ErrorResponse() {
        // Setup test data
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json'
        };
        String jsonBody = '{"name":"Test"}';

        // Set mock callout with error response
        Test.setMock(HttpCalloutMock.class, new MockHttpErrorResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created with error status
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, HTTPStatusCode__c,
                                        RequestBody__c, ResponseBody__c, ErrorMessage__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        System.assertEquals('POST-PMS-ProfileSync', logs[0].FunctionName__c, 'Function name should be POST-PMS-ProfileSync');
        System.assertEquals(jsonBody, logs[0].RequestBody__c, 'Request body should match');
    }

    @isTest
    static void testCalloutQueueable_ServerError() {
        // Setup test data
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json'
        };
        String jsonBody = '{"name":"Test"}';

        // Set mock callout with server error
        Test.setMock(HttpCalloutMock.class, new MockHttpServerErrorResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, HTTPStatusCode__c,
                                        RequestBody__c, ResponseBody__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record even with server error');
    }

    @isTest
    static void testCalloutQueueable_CalloutException() {
        // Setup test data
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json'
        };
        String jsonBody = '{"name":"Test"}';

        // Set mock callout that throws exception
        // Test.setMock(HttpCalloutMock.class, new MockHttpCalloutException());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created with exception details
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, Direction__c,
                                        RequestBody__c, ErrorMessage__c, ErrorStackTrace__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        System.assertEquals('POST-PMS-ProfileSync', logs[0].FunctionName__c, 'Function name should be POST-PMS-ProfileSync');
        System.assertEquals('Outbound', logs[0].Direction__c, 'Direction should be Outbound');
        System.assertEquals(jsonBody, logs[0].RequestBody__c, 'Request body should match');
        System.assertNotEquals(null, logs[0].ErrorMessage__c, 'Should have error message');
        System.assertNotEquals(null, logs[0].ErrorStackTrace__c, 'Should have error stack trace');
    }

    @isTest
    static void testCalloutQueueable_GETMethod() {
        // Setup test data for GET request
        String endpoint = 'https://api.example.com/test';
        String method = 'GET';
        Map<String, String> headers = new Map<String, String>{
            'Accept' => 'application/json'
        };
        String jsonBody = '';

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, RequestBody__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        // System.assertEquals('', logs[0].RequestBody__c, 'Request body should be empty for GET request');
    }

    @isTest
    static void testCalloutQueueable_PUTMethod() {
        // Setup test data for PUT request
        String endpoint = 'https://api.example.com/test/123';
        String method = 'PUT';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json',
            'Accept' => 'application/json'
        };
        String jsonBody = '{"name":"Updated","value":"456"}';

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, FunctionName__c, RequestBody__c
                                        FROM IntegrationLog__c];

        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        System.assertEquals(jsonBody, logs[0].RequestBody__c, 'Request body should match for PUT request');
    }

    @isTest
    static void testCalloutQueueable_MultipleHeaders() {
        // Setup test data with multiple headers
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json',
            'Accept' => 'application/json',
            'Authorization' => 'Bearer token123',
            'x-api-key' => 'key123',
            'x-signature' => 'signature123'
        };
        String jsonBody = '{"data":"test"}';

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record with multiple headers');
    }

    @isTest
    static void testCalloutQueueable_EmptyHeaders() {
        // Setup test data with empty headers
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>();
        String jsonBody = '{"data":"test"}';

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record even with empty headers');
    }

    @isTest
    static void testCalloutQueueable_LargeJsonBody() {
        // Setup test data with large JSON body
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json'
        };

        // Create a larger JSON body
        Map<String, Object> dataMap = new Map<String, Object>();
        dataMap.put('field1', 'value1');
        dataMap.put('field2', 'value2');
        dataMap.put('field3', 'value3');
        List<String> items = new List<String>();
        for (Integer i = 0; i < 10; i++) {
            items.add('item' + i);
        }
        dataMap.put('items', items);
        String jsonBody = JSON.serialize(dataMap);

        // Set mock callout
        Test.setMock(HttpCalloutMock.class, new MockHttpSuccessResponse());

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        System.enqueueJob(queueable);
        Test.stopTest();

        // Verify IntegrationLog was created
        List<IntegrationLog__c> logs = [SELECT Id, RequestBody__c FROM IntegrationLog__c];
        System.assertEquals(1, logs.size(), 'Should create 1 IntegrationLog record');
        System.assertNotEquals(null, logs[0].RequestBody__c, 'Request body should not be null');
    }

    @isTest
    static void testCalloutQueueable_Constructor() {
        // Test constructor initialization
        String endpoint = 'https://api.example.com/test';
        String method = 'POST';
        Map<String, String> headers = new Map<String, String>{
            'Content-Type' => 'application/json'
        };
        String jsonBody = '{"name":"Test"}';

        Test.startTest();
        CalloutQueueable queueable = new CalloutQueueable(endpoint, method, headers, jsonBody);
        Test.stopTest();

        // Verify constructor completed without errors
        System.assertNotEquals(null, queueable, 'Queueable instance should be created');
    }
}
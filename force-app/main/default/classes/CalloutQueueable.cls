public class CalloutQueueable implements Queueable, Database.AllowsCallouts {
    private String endpoint;
    private Map<String,String> headers; 
    private String jsonBody;
    private String method;

    public CalloutQueueable(String ep,String meth, Map<String,String> header,String json_body) {
        this.endpoint = ep; 
        this.headers = header; 
        this.jsonBody = json_body;
        this.method = meth;

        System.debug(this.jsonBody);
    }

    public void execute(QueueableContext context) {
        HttpRequest req;
        HttpResponse response;
        String errorMessage;
        String stackTrace;
        String responseLog = '';
        String httpCode = '';
        try {
            req = new HttpRequest();
            req.setEndpoint(this.endpoint);
            req.setMethod(method);
            for(String key :headers.keyset()){
                req.setHeader(key, headers.get(key));
            }
            req.setBody(this.jsonBody);

            Http http = new Http();
            // System.debug('http request '+this.httpReq);
            response = http.send(req);

            System.debug('Response Status: ' + response.getStatus());
            System.debug('Response Status Code: ' + response.getStatusCode());
            System.debug('Response Body: ' + response.getBody());

            if (response.getStatusCode() >= 200 && response.getStatusCode() < 300) {
                System.debug('Callout successful');
            } else {
                System.debug('Callout failed with status: ' + response.getStatus());
            }

            if(response!=null){
                httpCode = String.valueOf(response.getStatusCode());
                responseLog = response.getBody();
            }

        } catch (Exception e) {
            System.debug('Exception occurred: ' + e.getMessage());
            System.debug('Exception occurred: ' + e.getStackTraceString());
            errorMessage = e.getMessage();
            stackTrace = e.getStackTraceString();
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('POST-PMS-ProfileSync')
                                                                                .direction('Outbound')
                                                                                .statusCode(String.ValueOf(!System.Test.isRunningTest()?httpCode:'200'))
                                                                                .requestBody(this.jsonBody)
                                                                                .responseBody(!System.Test.isRunningTest()?responseLog:'mock')
                                                                                .errorMessage(errorMessage)
                                                                                .errorStackTrace(stackTrace)
                                                                                .build();
        insert log;
    }
}
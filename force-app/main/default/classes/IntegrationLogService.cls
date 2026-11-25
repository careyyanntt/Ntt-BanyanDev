/**
 * History:
 * 2026-08-10: DigitalAlchemy
 * Added publishAsEvent — insert log; performed synchronously inside a caller's transaction is
 * silently rolled back if that transaction later throws (confirmed empirically: PROD has zero
 * IntegrationLog__c rows with HTTPStatusCode__c = 'Error', across every caller of this builder,
 * despite known real failures). publishAsEvent maps a built IntegrationLog__c onto
 * ApplicationLogEvent__e (Publish Immediately) instead, so the eventual insert (done by
 * ApplicationLogEventTrigger) runs in its own transaction and survives the original rollback.
 * Existing callers are unaffected — this is an additive opt-in, not a change to the builder.
 *
 * 2026-08-12: DigitalAlchemy
 * requestBody() used String.replaceAll(' ','') to strip spaces, which runs through the regex
 * engine. A large, space-dense request body (e.g. guest profile payloads with free-text
 * address/name fields) can exceed Salesforce's regex-complexity governor limit and throw
 * System.LimitException: Regex too complicated. Since callers such as AccountListener build this
 * log outside their try/catch (by design, to capture every request/response), that exception was
 * unhandled and rolled back the caller's entire transaction, including already-successful work.
 * Switched to String.replace(' ','') — a literal substring replace with identical output that
 * never invokes the regex engine, so it carries no complexity-limit risk regardless of payload
 * size or space density.
 */
public class IntegrationLogService {
    public IntegrationLogService() {

    }

    // ─── Public API ──────────────────────────────────────────────────────────

    // Publishes a built (not-yet-inserted) IntegrationLog__c as an ApplicationLogEvent__e instead
    // of inserting it directly, so the eventual insert survives a rollback of the caller's own
    // transaction. See class history above for why this exists.
    public static void publishAsEvent(IntegrationLog__c log) {
        EventBus.publish(new ApplicationLogEvent__e(
            Source__c           = log.FunctionName__c,
            Category__c         = log.Direction__c,
            Status__c           = log.HTTPStatusCode__c,
            RequestPayload__c   = log.RequestBody__c,
            ResponsePayload__c  = log.ResponseBody__c,
            Message__c          = log.ErrorMessage__c,
            Detail__c           = log.ErrorStackTrace__c
        ));
    }

    public class IntegrationLogBuilder{
        private IntegrationLog__c log;
        public IntegrationLogBuilder(){
            this.log = new IntegrationLog__c();
        }
        public IntegrationLogBuilder functionName(String functionName){
            this.log.FunctionName__c = functionName;
            return this;
        }
        public IntegrationLogBuilder direction(String direction){
            this.log.Direction__c = direction;
            return this;
        }
        public IntegrationLogBuilder statusCode(String statusCode){
            this.log.HTTPStatusCode__c = statusCode;
            return this;
        }
        public IntegrationLogBuilder requestBody(String requestBody){
            if(requestBody==null) requestBody='';
            // Literal replace, not replaceAll — replaceAll runs through the regex engine and can throw
            // System.LimitException: Regex too complicated on large, space-dense payloads.
            // James Jiang: 2026.11.06, remove 'replace' logic
            // this.log.RequestBody__c = requestBody.replace(' ','');
            this.log.RequestBody__c = requestBody;
            if(this.log.RequestBody__c.length() >=130000){
                this.log.RequestBody__c = this.log.RequestBody__c.substring(0,130000);
            }
            return this;
        }
        public IntegrationLogBuilder responseBody(String responseBody){
            if(responseBody==null) responseBody='';
            this.log.ResponseBody__c = responseBody;
            if(this.log.ResponseBody__c.length() >=130000){
                this.log.ResponseBody__c = this.log.ResponseBody__c.substring(0,130000);
            }
            return this;
        }
        public IntegrationLogBuilder errorMessage(String message){
            this.log.ErrorMessage__c = message; 
            return this;
        }
        public IntegrationLogBuilder errorStackTrace(String stack){
            this.log.ErrorStackTrace__c = stack;
            return this;
        }
        public IntegrationLog__c build(){
            return this.log;
        }
    }

}
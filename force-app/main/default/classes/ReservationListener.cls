@RestResource(urlMapping='/v1/reservation/*')
global with sharing class ReservationListener {
   
    @httpPost 
    global static Response insertReservation(){
        RestRequest req = RestContext.request;
        RestResponse res = Restcontext.response;
        Response resp = new Response();

        try{
            String reqBodytxt = RestContext.Request.requestBody.toString();    
            ReservationService.ReservationRequest requestBody = (ReservationService.ReservationRequest)JSON.deserialize(reqBodytxt, ReservationService.ReservationRequest.class); 
            ReservationService.ReservationCreation handler = new ReservationService.ReservationCreation(requestBody);
            handler.execute();
            requestBody = handler.getResult();

            resp = handleSuccess(res, requestBody.reservation.Id);
        }catch(CustomException ex){
            resp = handleError(res,ex,503);
        }catch(Exception ex){ 

            // if (ex.getMessage().contains('DUPLICATE_VALUE, duplicate value found: combinedKey__c duplicates value')) {
            if (ex.getMessage().contains('DUPLICATE_VALUE')) {
                resp = handleError(res,ex,501);
            }else{
                resp = handleError(res,ex);
            }
        }
        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('POST-Reservation')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.ValueOf(res.statusCode))
                                                                                .requestBody(RestContext.Request.requestBody.toString())
                                                                                .responseBody(JSON.serialize(resp))
                                                                                .errorMessage(String.join(resp.errors, ',\n'))
                                                                                .errorStackTrace(resp.stackTrace)
                                                                                .build();
        insert log;

        return resp;
    }

    @TestVisible
    private static Response handleSuccess(RestResponse res,Id reservationId){
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = reservationId;
        resp.success = true; 
        resp.errors = new List<String>();
        return resp;
    }
    @TestVisible
    private static Response handleError(RestResponse res,Exception ex){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');
        System.debug('ERROR -> '+ex.getStackTraceString());
        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();
        return resp;
    }
    @TestVisible
    private static Response handleError(RestResponse res,Exception ex,Integer statusCode){
        res.statusCode = statusCode;
        res.addHeader('Content-Type', 'application/json');
        System.debug('ERROR -> '+ex.getStackTraceString());
        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{ex.getMessage()};
        resp.stackTrace = ex.getStackTraceString();
        return resp;
    }
    @TestVisible
    private static Response handleError(RestResponse res,String message){
        res.statusCode = 500;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = null;
        resp.success = false; 
        resp.errors = new List<String>{message};
        return resp;
    }

    global class ReservationRequest{
        global Reservation__c reservation;
        global List<Reservation_Line_Item__c> reservationDailys;
    }
    global class Response{
        global Id id;
        global Boolean success;
        global List<String> errors;
        private String stackTrace;
    }
    global class ReservationListenerException extends Exception {}

}
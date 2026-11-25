@RestResource(urlMapping='/v1/Cnx_historic/*')
global with sharing class CinnoxHistoricListener {
    @httpPost
    global static Response CinnoxHistoricListener() {
        TriggerActivation.getInstance().isRunTrigger = false;
        RestRequest req = RestContext.request;
        RestResponse res = Restcontext.response;
        Response resp = new Response();

        String reqBodytxt = RestContext.Request.requestBody.toString();    
        System.debug(reqBodytxt);
        AccountRequest requestBody = (AccountRequest)JSON.deserialize(reqBodytxt, AccountRequest.class); 
        
        List<Account> recordsBaseEmail = [ SELECT Id,Wechat__c,DataSource__c FROM Account where PersonEmail = :requestBody.email ];
        if(recordsBaseEmail != null && !recordsBaseEmail.isEmpty()) {
            System.debug('CinnoxHistoricListener : Email exsit in CRM, only upsert cinnox member...');
            
            for (Account acc : recordsBaseEmail) {

                if (requestBody.customField.cf_club == 'ANVC') {
                    acc.cf_club_ANVC__c = requestBody.customField.cf_club;
                    if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                        acc.cf_membershipnumber_ANVC__c = requestBody.customField.cf_membershipnumber;
                    }                                     
                }  

                if (requestBody.customField.cf_club == 'ANVC - Heritage') {
                    acc.cf_club_ANVC_Heritage__c = requestBody.customField.cf_club;
                    if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                        acc.cf_membershipnumber_ANVC_Heritage__c = requestBody.customField.cf_membershipnumber;
                    }                                     
                }

                if (requestBody.customField.cf_club == 'BTPC') {
                    acc.cf_club_BTPC__c = requestBody.customField.cf_club;
                    if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                        acc.cf_membershipnumber_BTPC__c = requestBody.customField.cf_membershipnumber;
                    }                                     
                }

                if (requestBody.customField.cf_club == 'TSC') {
                    acc.cf_club_TSC__c = requestBody.customField.cf_club;
                    if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                        acc.cf_membershipnumber_TSC__c = requestBody.customField.cf_membershipnumber;
                    }                                     
                }

                if (acc.DataSource__c == 'CINNOX'){
                    try {
                        List<String> parts = requestBody.birthday.split('/');
                        String prefix = parts[2].length()>2?'':(parts[2]>'26' ? '19':'20');
                        acc.PersonBirthdate = Date.valueOf(prefix + parts[2] + '-' + parts[1] + '-' + parts[0]);
                    } catch (Exception e) {
                        System.debug('Birthday column process failure!');
                    }
                }

            }

            update recordsBaseEmail;
            resp = testhandleSuccess(res, recordsBaseEmail.get(0).Id,requestBody);
            return resp;


        } else{
           
            RecordType personAccount = new RecordType();
            List<RecordType> allRecordTypes = [SELECT Id, DeveloperName FROM RecordType WHERE DeveloperName = 'PersonAccount' and SobjectType = 'Account' ]; 
            if(allRecordTypes != null && !allRecordTypes.isEmpty()) {
                personAccount = allRecordTypes.get(0);

                Account newAccount = new Account();
            newAccount.RecordTypeId = personAccount.Id;
          
            if (String.isNotBlank(requestBody.firstName)) {
                newAccount.FirstName = requestBody.firstName;
            }
            
            if (String.isNotBlank(requestBody.lastName)) {
                newAccount.LastName = requestBody.lastName;
            }
            
            if (requestBody.mobilePhone != null && !requestBody.mobilePhone.isEmpty()) {
                newAccount.PersonMobilePhone = requestBody.mobilePhone.get(0);                  
            }

            if (requestBody.email != null && !requestBody.email.isEmpty()) {
                newAccount.PersonEmail = requestBody.email.get(0);  

                if (String.isNotBlank(requestBody.EmailFormatted)) {
                    newAccount.EmailFormatted__c = requestBody.EmailFormatted; 
                    newAccount.EmailFormattedResult__c = requestBody.EmailFormattedResult;   
                }             
            }

            if (requestBody.facebook != null && !requestBody.facebook.isEmpty()) {
                newAccount.Facebook__c = requestBody.Facebook.get(0);                   
            }
            if (requestBody.WhatsApp != null && !requestBody.WhatsApp.isEmpty()) {
                newAccount.WhatsApp__c = requestBody.WhatsApp.get(0);                   
            }
            if (requestBody.wechat != null && !requestBody.wechat.isEmpty()) {
                newAccount.Wechat__c = requestBody.wechat.get(0);                  
            }
            if (requestBody.LINE != null && !requestBody.LINE.isEmpty()) {
                newAccount.LINE__c = requestBody.LINE.get(0);                  
            }
            if (requestBody.Twitter != null && !requestBody.Twitter.isEmpty()) {
                newAccount.Twitter__c = requestBody.Twitter.get(0);                  
            }
            if (requestBody.LinkedIn != null && !requestBody.LinkedIn.isEmpty()) {
                newAccount.LinkedIn__c = requestBody.LinkedIn.get(0);                  
            }  

            if (String.isNotBlank(requestBody.jobTitle)) {
                newAccount.PersonTitle = requestBody.jobTitle;
            }

            try {
                List<String> parts = requestBody.birthday.split('/');
                String prefix = parts[2].length()>2?'':(parts[2]>'26' ? '19':'20');
                newAccount.PersonBirthdate = Date.valueOf(prefix + parts[2] + '-' + parts[1] + '-' + parts[0]);
            } catch (Exception e) {
                System.debug('Birthday column process failure!');
            }


            // if (String.isNotBlank(requestBody.birthday)) {
                
            //     try {
            //         newAccount.PersonBirthdate = Date.valueOf(requestBody.birthday.replace('T', ' ').replace('Z', '').replace('/', '-'));
                    
            //     } catch (Exception e) {
                    
            //         try {
            //             List<String> parts = requestBody.birthday.split('/');
            //             newAccount.PersonBirthdate = Date.valueOf(parts[2] + '-' + parts[1] + '-' + parts[0]);
                        
            //         } catch (Exception ex) {
            //             System.debug('Birthday column process failure!');
                        
            //         }
                    
            //     }
                
                
            // }

            if (String.isNotBlank(requestBody.language)) {
                newAccount.Language__pc = requestBody.language;
            }

            Address addr = new Address();
            if (requestBody.addresses != null && !requestBody.addresses.isEmpty()) {

                newAccount.PersonMailingStreet = requestBody.addresses.get(0).street;
                newAccount.PersonMailingCity = requestBody.addresses.get(0).city;   
                newAccount.PersonMailingState = requestBody.addresses.get(0).state;
                newAccount.PersonMailingPostalCode = requestBody.addresses.get(0).zipcode;
                newAccount.PersonMailingCountry = requestBody.addresses.get(0).country;
                               
            }

            newAccount.Created_Date_Time_cinnox__c = System.now();

            if (requestBody.customField.cf_consent == 'true') {
                newAccount.PersonHasOptedOutOfEmail = false;                                   
            }else {
                newAccount.PersonHasOptedOutOfEmail = true;   
            }


            if (requestBody.customField.cf_club == 'ANVC') {
                newAccount.cf_club_ANVC__c = requestBody.customField.cf_club;
                if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                    newAccount.cf_membershipnumber_ANVC__c = requestBody.customField.cf_membershipnumber;
                }                                     
            }  

            if (requestBody.customField.cf_club == 'ANVC - Heritage') {
                newAccount.cf_club_ANVC_Heritage__c = requestBody.customField.cf_club;
                if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                    newAccount.cf_membershipnumber_ANVC_Heritage__c = requestBody.customField.cf_membershipnumber;
                }                                     
            }

            if (requestBody.customField.cf_club == 'BTPC') {
                newAccount.cf_club_BTPC__c = requestBody.customField.cf_club;
                if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                    newAccount.cf_membershipnumber_BTPC__c = requestBody.customField.cf_membershipnumber;
                }                                     
            }

            if (requestBody.customField.cf_club == 'TSC') {
                newAccount.cf_club_TSC__c = requestBody.customField.cf_club;
                if (String.isNotBlank(requestBody.customField.cf_membershipnumber)) {
                    newAccount.cf_membershipnumber_TSC__c = requestBody.customField.cf_membershipnumber;
                }                                     
            }

            newAccount.DataSource__c = 'CINNOX';

            insert newAccount;
            }
            

            List<Account> newRecords = [ SELECT Id  FROM Account where PersonEmail = :requestBody.email ];
            
            resp = handleSuccess(res, newRecords.get(0).Id);
            return resp;
        }
        
    }

    @TestVisible
    private static Response testhandleSuccess(RestResponse res,Id customerId,AccountRequest requestBody){
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = customerId;
        resp.success = true; 
        resp.errors = new List<String>();
        resp.stackTrace = requestBody.lastName;
        return resp;
    }


    @TestVisible
    private static Response handleSuccess(RestResponse res,Id customerId){
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');

        Response resp = new Response();
        resp.id = customerId;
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

    global class AccountRequest{
        global String     id;
        global String     firstName;
        global String     lastName;
        global String[]   mobilePhone;
        global String[]   workPhone;
        global String[]   homePhone;
        global String[]   otherPhone;
        global String[]   email;
        global String[]   personalEmail;
        global String[]   otherEmail;
        global String[]   facebook;
        global String[]   whatsApp;
        global String[]   weChat;
        global String[]   line;
        global String[]   twitter;
        global String[]   linkedin;
        global String[]   googlebiz;
        global String[]   woztellwhatsapp;
        global String[]   woztellfacebook;
        global String[]   woztellinstagram;
        global String     companyName;
        global String     department;
        global String     jobTitle;
        global String     birthday;
        global String     language;
        global List<addresses>   addresses;
        global String     customerType;
        global String     cinnox_group;
        global String     level;
        global String     ownerId;
        global String     ownerName;
        global String     ownerDepartment;
        global String[]   sharedWith;
        global String[]   slaveContacts;
        global CustomField     customField;  

        global String   EmailFormatted;
        global String   EmailFormattedResult;
    }

    global class Response{
        global Id id;
        global Boolean success;
        global List<String> errors;
        private String stackTrace;
    }
    global class CustomField {
        global String cf_club;
        global String cf_consent;
        global String cf_consentwithbanyan;
        global String cf_membershipnumber;
        global String cf_terms;
        global String cf_vip;
    }
    global class addresses {
        global String street;
        global String city;
        global String state;
        global String zipcode;
        global String country;
    }

}
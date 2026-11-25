/** 
  * @description: query stay list
  * @parameter:
  *     accountId: 18-digit Id
  *     reservationStatus: multi-select: Confirmation，Itinerary，Cancellation，Checked In，Checked Out
  *     orderBy: single-select: CancellationDate, ArrivalDate, DepartureDate
  *     sortOrder: single-select: asc, desc
  *     offset: number
  *     limit: number
  * @response:
  *     success: stay list
  *     error:  error msg;
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260507     NTT DATA                       init for WeChat Mini Program integration project
  * 20260626     DigitalAlchemy                 add field is_synxis_booking
  * 20260914     DigitalAlchemy                 add field Total_Rate_Amount__c, Cancellation_Number__c
  *  
  * @usage: 
  * - WeChat Mini Program to query stay list by account Id and reservation status
  * 
  * @notes: 
  * - 
  */
@RestResource(urlMapping='/v1/member/stays')
global with sharing class GetStayListAPI {
    private static RestRequest req = RestContext.request;
    private static RestResponse resp = RestContext.response;
    
    @httpGet
    global static void GetStayList() {
        errorMessage errMsg;
        try {
            resp.addHeader('Content-Type', 'application/json');
            Map<String, Object> response = new Map<String, Object>();
            errMsg = processRequest(response);

            if (errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(response);
            }
        } catch (Exception e) {
            System.debug('Error in getStayList: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        SObjectType sObjType = Schema.getGlobalDescribe().get('IntegrationLog__c');
        DescribeFieldResult fieldDesc = sObjType.getDescribe().fields.getMap().get('ResponseBody__c')?.getDescribe();
        Integer maxLen = fieldDesc.getLength();
        String responseBodyStr = resp.responseBody.toString();
        if (responseBodyStr.length() > maxLen) {
            responseBodyStr =  responseBodyStr.substring(0, maxLen);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getStayList')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.valueOf(resp.statusCode))
                                                                                .requestBody(String.valueOf(req.Params))
                                                                                .responseBody(responseBodyStr)
                                                                                .errorMessage(errMsg?.msg)
                                                                                .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try {
            String accountId = req.params.get('accountId');
            String reservationStatus = req.params.get('reservationStatus');
            String orderByParam = req.params.get('orderBy');
            String sortOrder = req.params.get('sortOrder');
            String offsetStr = req.params.get('offset');
            String limitStr = req.params.get('limit');
            if (String.isBlank(accountId) || String.isBlank(reservationStatus) || String.isBlank(orderByParam) || String.isBlank(sortOrder) || String.isBlank(offsetStr) || String.isBlank(limitStr)) {
                return new errorMessage('MISSING_PARAMETER', 'Parameter:accountId,reservationStatus,orderBy,sortOrder,offset,limit is required');
            }

            String orderBy = 'CreatedDate';
            Map<String, String> orderByMapping = new Map<String, String>{
                'CreatedDate' => 'CreatedDate',
                'ArrivalDate' => 'Arrival_Date__c',
                'DepartureDate' => 'Departure_Date__c',
                'CancellationDate' => 'Cancellation_Date__c'
            };
            String mapped = orderByMapping.get(orderByParam);
            if (mapped != null) {
                orderBy = mapped;
            }

            Set<String> statusSet = new Set<String>();
            if (String.isNotBlank(reservationStatus)) {
                List<String> parts = reservationStatus.split(',');
                for (String p : parts) {
                    String trimmed = p.trim();
                    if (String.isNotBlank(trimmed)) {
                        statusSet.add(trimmed);
                    }
                }
            }

            Integer pageLimit = 30;
            pageLimit = Integer.valueOf(limitStr);
            if (pageLimit <= 0) pageLimit = 30;
            if (pageLimit > 2000) pageLimit = 2000;
            
            Integer pageOffset = 0;
            pageOffset = Integer.valueOf(offsetStr);
            if (pageOffset < 0) pageOffset = 0;

            sortOrder = sortOrder.toUpperCase() == 'DESC' ? 'DESC' : 'ASC';
            String mainQuery = buildMainQuery(accountId, statusSet, orderBy, sortOrder, pageLimit, pageOffset);
            List<Reservation__c> reservations = Database.query(mainQuery);
            Integer totalSize = getTotalCount(accountId, statusSet);

            List<Map<String, Object>> records = new List<Map<String, Object>>();
            
            for (Reservation__c res : reservations) {
                Map<String, Object> summary = new Map<String, Object>();
                summary.put('Cancellation_Number__c',res.Cancellation_Number__c);
                summary.put('Room_Id__c', res.Room_Id__c);
                summary.put('Reservation_Status__c', res.Reservation_Status__c);

                if (res.Source_Code__c == 'BTW') {
                    summary.put('is_synxis_booking', true);
                } else {
                    summary.put('is_synxis_booking', false);
                }
                
                summary.put('BookingEngineConfirmNo__c', res.BookingEngineConfirmNo__c);  
                summary.put('IsQualifiedStay__c', res.IsQualifiedStay__c);

                if (res.SourceCode__c != null) {
                    Map<String, Object> scode = new Map<String, Object>();
                    scode.put('Description_CN__c', res.SourceCode__r.Description_CN__c);
                    summary.put('SourceCode__r', scode);
                }
                summary.put('Source_Code__c', res.Source_Code__c);
                summary.put('Total_Rate_Amount__c',res.Total_Rate_Amount__c);
                summary.put('TotalUSD__c', res.TotalUSD__c);
                summary.put('Room_Type__c', res.Room_Type__c);
                summary.put('RoomTypeDescription__c', res.RoomTypeDescription__c);
                summary.put('Rate_Currency__c', res.Rate_Currency__c);
                summary.put('Rate_Amount__c', res.Rate_Amount__c);
                summary.put('Child_Count__c', res.Child_Count__c);
                summary.put('Adult_Count__c', res.Adult_Count__c);
                summary.put('Departure_Date__c', res.Departure_Date__c);
                summary.put('Arrival_Date__c', res.Arrival_Date__c);
                summary.put('CreatedDate', res.CreatedDate);
                summary.put('Confirmation_Id__c', res.Confirmation_Id__c);

                if (res.Property__c != null) {
                Map<String, Object> prop = new Map<String, Object>();
                
                    summary.put('Property__r', prop);
                    prop.put('SynxisPropertyCode__c', res.Property__r.SynxisPropertyCode__c);
                    prop.put('Hotel_Id__c', res.Property__r.Hotel_Id__c);
                    prop.put('Name', res.Property__r.Name);
                }

                summary.put('Id', res.Id);
                
                records.add(summary);
            }

            response.put('records', records);
            response.put('done', (pageOffset + pageLimit) >= totalSize);
            response.put('totalPages', (totalSize + pageLimit - 1) / pageLimit);
            response.put('offset', pageOffset);
            response.put('limit', pageLimit);
            response.put('totalSize', totalSize);
        }
        catch (Exception e) {
            return new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
        }
        return null;
    }

    public class errorMessage {
        public String code {get;set;}
        public String msg {get;set;}
        public errorMessage (String code, String msg) {
            this.code = code;
            this.msg = msg;
        }
    }

    private static String buildMainQuery(String accountId, Set<String> statusSet, String orderBy, String sortOrder, Integer pageLimit, Integer pageOffset) {
        String whereClause = buildWhereClause(accountId, statusSet);
        String query = 'SELECT Id, Property__c,Room_Id__c, Property__r.Name, Property__r.Hotel_Id__c,Room_Type__c,Property__r.SynxisPropertyCode__c, '
            + 'Arrival_Date__c,Departure_Date__c,CreatedDate,Adult_Count__c,Child_Count__c, Rate_Amount__c,Rate_Currency__c,RoomTypeDescription__c, '
            + 'Reservation_Status__c,BookingEngineConfirmNo__c,Reservation_Id_PMS__c, Source_Code__c,SourceCode__c,SourceCode__r.Description_CN__c,TotalUSD__c,IsQualifiedStay__c, '
            + 'Total_Rate_Amount__c,Cancellation_Number__c,Confirmation_Id__c '
            + 'From Reservation__c';
        if (String.isNotBlank(whereClause)) {
            query += ' WHERE ' + whereClause;
        }
        query += ' ORDER BY ' + orderBy + ' ' + sortOrder;
        query += ' LIMIT ' + pageLimit + ' OFFSET ' + pageOffset;
        System.debug('Main Query: ' + query);
        return query;
    }
    
    private static String buildWhereClause(String accountId, Set<String> statusSet) {
        List<String> conditions = new List<String>();
        
        if (String.isNotBlank(accountId)) {
            conditions.add('Guest__c = \'' + String.escapeSingleQuotes(accountId) + '\'');
        }
        
        if (statusSet != null && !statusSet.isEmpty()) {
            List<String> quotedStatuses = new List<String>();
            for (String s : statusSet) {
                quotedStatuses.add('\'' + String.escapeSingleQuotes(s) + '\'');
            }
            String inClause = 'Reservation_Status__c IN (' + String.join(quotedStatuses, ',') + ')';
            conditions.add(inClause);
        }
        
        return conditions.isEmpty() ? '' : String.join(conditions, ' AND ');
    }
    
    private static Integer getTotalCount(String accountId, Set<String> statusSet) {
        String whereClause = buildWhereClause(accountId, statusSet);
        String query = 'SELECT COUNT(Id) FROM Reservation__c';
        if (String.isNotBlank(whereClause)) {
            query += ' WHERE ' + whereClause;
        }
        AggregateResult ar = Database.query(query);
        return (Integer) ar.get('expr0');
    }

    private static void buildErrorResponse(errorMessage errMsg) {
        resp.statusCode = 400;

        Map<String, Object> errorResponse = new Map<String, Object>();
        errorResponse.put('status', 'failed');
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        resp.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> response) {
        resp.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('data', response);
        resp.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }
}
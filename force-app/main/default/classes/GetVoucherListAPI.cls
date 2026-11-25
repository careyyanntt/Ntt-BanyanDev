/** 
  * @description: query voucher list
  * @parameter:
  *     accountId: 18-digit Id
  *     category: multi-select: ?
  *     status: multi-select: ?
  *     orderBy: single-select:?
  *     sortOrder: single-select: asc, desc
  *     offset: number (opitional)
  *     limit: number (opitional)
  * @response:
  *     success: voucher list
  *     error:  error msg;
  *
  * @modification history:
  * Date         Author               			Description
  * -----------  -------------------  			-----------------------------------------------
  * 20260507     NTT DATA                       init for WeChat Mini Program integration project
  * 20260816     DA                             Add fileds Category__c,RemaningValue, ReservedDateTime, ReservedValue
  * 20260908     DA                             Add fields RedeemedDate__c，RedeemedProperty__r.Hotel_Id__c,RedeemedProperty__r.Name; Set param offset&limit as not required.
  * 
  * @usage: 
  * - WeChat Mini Program to query voucher list by account Id,  status and category
  * 
  * @notes: 
  * - 
  */
@RestResource(urlMapping='/v1/member/vouchers')
global with sharing class GetVoucherListAPI {
private static RestRequest req = RestContext.request;
    private static RestResponse res = RestContext.response;
    
    @httpGet
    global static void GetVoucherList() {
        errorMessage errMsg;
        try {
            res.addHeader('Content-Type', 'application/json');
            Map<String, Object> response = new Map<String, Object>();
            errMsg = processRequest(response);

            if (errMsg != null) {
                buildErrorResponse(errMsg);
            } else {
                buildSuccessResponse(response);
            }
        } catch (Exception e) {
            System.debug('Error in getVoucherList: ' + e.getMessage());
            errMsg = new errorMessage('SERVER_ERROR', 'An internal error occurred: ' + e.getMessage() + e.getStackTraceString());
            buildErrorResponse(errMsg);
        }

        SObjectType sObjType = Schema.getGlobalDescribe().get('IntegrationLog__c');
        DescribeFieldResult fieldDesc = sObjType.getDescribe().fields.getMap().get('ResponseBody__c')?.getDescribe();
        Integer maxLen = fieldDesc.getLength();
        String responseBodyStr = res.responseBody.toString();
        if (responseBodyStr.length() > maxLen) {
            responseBodyStr =  responseBodyStr.substring(0, maxLen);
        }

        IntegrationLog__c log = new IntegrationLogService.IntegrationLogBuilder().functionName('getVoucherList')
                                                                                .direction('Inbound')
                                                                                .statusCode(String.valueOf(res.statusCode))
                                                                                .requestBody(String.valueOf(req.Params))
                                                                                .responseBody(responseBodyStr)
                                                                                .errorMessage(errMsg?.msg)
                                                                                .build();
        insert log;
    }

    private static errorMessage processRequest(Map<String, Object> response) {
        try {
            String accountId = req.params.get('accountId');
            String voucherStatus = req.params.get('status');
            String category = req.params.get('category');
            String orderByParam = req.params.get('orderBy');
            String sortOrder = req.params.get('sortOrder');
            String offsetStr = req.params.get('offset');
            String limitStr = req.params.get('limit');
            if (String.isBlank(accountId) || String.isBlank(voucherStatus) || String.isBlank(orderByParam) || String.isBlank(sortOrder)) {
                return new errorMessage('MISSING_PARAMETER', 'Parameter:accountId,category,status,orderBy,sortOrder is required');
            }

            String orderBy = 'EffectiveDate';
            Map<String, String> orderByMapping = new Map<String, String>{
                'ExpirationDate' => 'ExpirationDate',
                'EffectiveDate' => 'EffectiveDate'
            };
            String mapped = orderByMapping.get(orderByParam);
            if (mapped != null) {
                orderBy = mapped;
            }

            Set<String> statusSet = new Set<String>();
            if (String.isNotBlank(voucherStatus)) {
                List<String> parts = voucherStatus.split(',');
                for (String p : parts) {
                    String trimmed = p.trim();
                    if (String.isNotBlank(trimmed)) {
                        statusSet.add(trimmed);
                    }
                }
            }

            Set<String> categorySet = new Set<String>();
            if (String.isNotBlank(category)) {
                List<String> parts = category.split(',');
                for (String p : parts) {
                    String trimmed = p.trim();
                    if (String.isNotBlank(trimmed)) {
                        categorySet.add(trimmed);
                    }
                }
            }

            Boolean usePagination = !(limitStr == null && offsetStr == null);
            Integer pageLimit = null;
            Integer pageOffset = null;

            if(usePagination){
                pageLimit = 30;
                pageOffset = 0;
                if(String.isNotBlank(limitStr)){
                    try {
                        pageLimit = Integer.valueOf(limitStr);
                    } catch (Exception e) {

                    }
                }
                if (pageLimit <= 0) pageLimit = 30;
                if (pageLimit > 2000) pageLimit = 2000;

                if(String.isNotBlank(offsetStr)) {
                    try {
                        pageOffset = Integer.valueOf(offsetStr);
                    } catch (Exception e){

                    }
                
                }
                if (pageOffset < 0) pageOffset = 0;

            }


            sortOrder = sortOrder.toUpperCase() == 'DESC' ? 'DESC' : 'ASC';
            String mainQuery = buildMainQuery(accountId, categorySet, statusSet, orderBy, sortOrder, pageLimit, pageOffset,usePagination);
            List<Voucher> vouchers = Database.query(mainQuery);
            Integer totalSize = getTotalCount(accountId, categorySet, statusSet);

            List<Map<String, Object>> records = new List<Map<String, Object>>();
            
            for (Voucher vou : vouchers) {
                Map<String, Object> summary = new Map<String, Object>();
                summary.put('ReservedValue',vou.ReservedValue);
                summary.put('ReservedDateTime', vou.ReservedDateTime);
                summary.put('CreatedDate', vou.CreatedDate);
                summary.put('ReservationKey', vou.ReservationKey);
                summary.put('ExpirationDateTime', vou.ExpirationDateTime);
                summary.put('EffectiveDateTime', vou.EffectiveDateTime);
                summary.put('RedeemedDate__c',vou.RedeemedDate__c);
                summary.put('RedeemedProperty__r.Name',vou.RedeemedProperty__r.Name);
                summary.put('RedeemedProperty__r.Hotel_Id__c',vou.RedeemedProperty__r.Hotel_Id__c);
                summary.put('RemainingValue',vou.RemainingValue);
                summary.put('RedeemedValue', vou.RedeemedValue);
                summary.put('PromotionId', vou.PromotionId);
                summary.put('BenefitId', vou.BenefitId);
                summary.put('Reason', vou.Reason);
                summary.put('TransactionJournalId', vou.TransactionJournalId);
                summary.put('UseDate', vou.UseDate);
                summary.put('EffectiveDate', vou.EffectiveDate);
                summary.put('VoucherCode', vou.VoucherCode);
                summary.put('AccountId', vou.AccountId);
                summary.put('ContactId', vou.ContactId);
                summary.put('LoyaltyProgramMember.Program.Name',vou.LoyaltyProgramMember.Program.Name);

                if (vou.LoyaltyProgramMemberId != null && vou.LoyaltyProgramMember.ProgramId != null) {
                    Map<String, Object> member = new Map<String, Object>();
                    Map<String, Object> memProgram = new Map<String, Object>();
                    
                    summary.put('LoyaltyProgramMember.Program', memProgram);
                    memProgram.put('Name', vou.LoyaltyProgramMember.Program.Name);
                    memProgram.put('Id', vou.LoyaltyProgramMember.Program.Id);
                    summary.put('LoyaltyProgramMember', member);
                    member.put('Id', vou.LoyaltyProgramMember.Id);
                    //summary.put('Program', vou.LoyaltyProgramMember.ProgramId);
                }

                summary.put('LoyaltyProgramMemberId', vou.LoyaltyProgramMemberId);
                summary.put('FaceValue', vou.FaceValue);
                summary.put('DiscountPercent', vou.DiscountPercent);
                summary.put('ExpirationDate', vou.ExpirationDate);
                summary.put('Category__c',vou.VoucherDefinition.Category__c);
                summary.put('VoucherDefinitionId', vou.VoucherDefinitionId);

                if (vou.VoucherDefinitionId != null) {
                    Map<String, Object> defini = new Map<String, Object>();
                 
                    //defini.put('Category__c',vou.VoucherDefinition.Category__c); 
                    summary.put('VoucherDefinition', defini);
                    defini.put('Terms_and_Conditions__c', vou.VoucherDefinition.Terms_and_Conditions__c);
                    defini.put('ImageUrl', vou.VoucherDefinition.ImageUrl);
                    defini.put('Expirationdate', vou.VoucherDefinition.Expirationdate);
                    defini.put('Name', vou.VoucherDefinition.Name);
                }
                summary.put('Status', vou.Status);
                summary.put('Name', vou.Name);
                summary.put('Id', vou.Id);

                


                if (vou.Reservation__c != null) {
                    Map<String, Object> reservations = new Map<String, Object>();
                    reservations.put('HotelId__c', vou.Reservation__r.HotelId__c);
                    summary.put('Reservation__r', reservations);
                }


                records.add(summary);
            }
            response.put('records', records);
            
            if(usePagination){
                response.put('totalPages', (totalSize + pageLimit - 1) / pageLimit);
                response.put('offset', pageOffset);
                response.put('limit', pageLimit);
                response.put('done', (pageOffset + pageLimit) >= totalSize);

            } else {
                response.put('totalPages', null);
                response.put('offset', null);
                response.put('limit', null);
                response.put('done', true);
                
            }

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

    private static String buildMainQuery(String accountId, Set<String> categorySet, Set<String> statusSet, String orderBy, String sortOrder, Integer pageLimit, Integer pageOffset, Boolean usePagination) {
        String whereClause = buildWhereClause(accountId, categorySet, statusSet);
        String query = 'SELECT Id, Name, VoucherDefinition.Name,VoucherDefinition.ExpirationDate,  VoucherDefinitionId, '
            + 'ExpirationDate, Status, DiscountPercent, FaceValue, LoyaltyProgramMemberId, LoyaltyProgramMember.Program.Name, '
            + 'ContactId, AccountId, VoucherCode, EffectiveDate, UseDate, TransactionJournalId, Reason, BenefitId, PromotionId, '
            + 'RedeemedValue, RemainingValue, EffectiveDateTime, ExpirationDateTime, ReservationKey, ReservedDateTime,CreatedDate, '
            + 'ReservedValue, VoucherDefinition.ImageURL, VoucherDefinition.Terms_and_Conditions__c ,VoucherDefinition.UsageCondition__c, '
            + 'VoucherDefinition.Description ,VoucherDefinition.Category__c,RedeemedProperty__r.Name,RedeemedProperty__r.Hotel_Id__c, RedeemedDate__c,LoyaltyProgramMember.ProgramId,Reservation__c,Reservation__r.HotelId__c '
            + 'From Voucher';
        if (String.isNotBlank(whereClause)) {
            query += ' WHERE ' + whereClause;
        }
        query += ' ORDER BY ' + orderBy + ' ' + sortOrder;

        if(usePagination) {
            query += ' LIMIT ' + pageLimit + ' OFFSET ' + pageOffset;
        }

        System.debug('Main Query: ' + query);
        return query;
    }
    
    private static String buildWhereClause(String accountId, Set<String> categorySet, Set<String> statusSet) {
        List<String> conditions = new List<String>();
        
        if (String.isNotBlank(accountId)) {
            conditions.add('Contact.AccountId = \'' + String.escapeSingleQuotes(accountId) + '\'');
        }

        if (categorySet != null && !categorySet.isEmpty()) {
            List<String> quotedCategory = new List<String>();
            for (String s : categorySet) {
                quotedCategory.add('\'' + String.escapeSingleQuotes(s) + '\'');
            }
            String inClause = 'VoucherDefinition.Category__c IN (' + String.join(quotedCategory, ',') + ')';
            conditions.add(inClause);
        }
        
        if (statusSet != null && !statusSet.isEmpty()) {
            List<String> quotedStatuses = new List<String>();
            for (String s : statusSet) {
                quotedStatuses.add('\'' + String.escapeSingleQuotes(s) + '\'');
            }
            String inClause = 'Status IN (' + String.join(quotedStatuses, ',') + ')';
            conditions.add(inClause);
        }
        
        return conditions.isEmpty() ? '' : String.join(conditions, ' AND ');
    }
    
    private static Integer getTotalCount(String accountId, Set<String> categorySet, Set<String> statusSet) {
        String whereClause = buildWhereClause(accountId, categorySet, statusSet);
        String query = 'SELECT COUNT(Id) FROM Voucher';
        if (String.isNotBlank(whereClause)) {
            query += ' WHERE ' + whereClause;
        }
        AggregateResult ar = Database.query(query);
        return (Integer) ar.get('expr0');
    }

    private static void buildErrorResponse(errorMessage errMsg) {
        res.statusCode = 400;

        Map<String, Object> errorResponse = new Map<String, Object>();
        errorResponse.put('status', 'failed');
        Map<String, String> err = new Map<String, String>();
        err.put('code', errMsg.code);
        err.put('msg', errMsg.msg);
        errorResponse.put('error', err);
        res.responseBody = Blob.valueOf(JSON.serialize(errorResponse));
    }

    private static void buildSuccessResponse(Map<String, Object> response) {
        res.statusCode = 200;

        Map<String, Object> successResponse = new Map<String, Object>();
        successResponse.put('status', 'success');
        successResponse.put('data', response);
        res.responseBody = Blob.valueOf(JSON.serialize(successResponse));
    }
}
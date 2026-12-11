/**
* @File Name : EmployeeAuthenticate.cls
* @Description :
* @Author :
* @Last Modified By :
* @Last Modified On : November 30, 2026
* @Modification Log :
*==============================================================================
* Ver | Date | Author | Modification
*==============================================================================
* 1.0 | November 30, 2026 |   | Initial Version
**/

public without sharing class EmployeeAuthenticate {

	public final static Decimal Limit_Failed_Login_Attempts = 3;
	public final static Decimal Limit_Failed_Login_Minutes= 15;
	public final static Long Limit_Password_Change_Days = 90;
    public final static Integer Limit_Password_Historys = 3;
    public final static String ErrMsg_Limit_Password_Historys = 'Please reset your password, this password has been used before';
    public final static String ErrMsg_Invalid_Password = 'Invalid Password';
    public final static String ErrMsg_Password_Expired = 'Password has expired';
    public final static String ErrMsg_PleaseLoginAgain = 'Please log in again';

	public static EmployeeAuthenticateResult login(String employeeId,String password){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
            sessionCache('loginFlowSession',UserInfo.getOrganizationId() + UserInfo.getSessionId().substring(15));
            
			result = getInitResult('login',employeeId);
            if(String.IsBlank(password)){
                throw new EmployeeAuthenticateException('Password is required.');
            }
			if(String.IsNotBlank(result.employeeInfo.One_Time_Token__c) 
               && result.employeeInfo.One_Time_Token_Expiry_Time__c !=null 
               && verifyTempPassword(password,result.employeeInfo))
            {
                audit('LoginFlow-OneTimeTokenLogin');
                result.oneTimeToken = result.employeeInfo.One_Time_Token__c;
                //if(String.IsBlank(result.employeeInfo.Security_Question__c)){
                result.nextAction = 'setPasswordWithSecurityQuestion';
                //}else{
                //	result.nextAction = 'setPasswordWithToken';
                //}
            }else{
				Boolean verifyPassword = verifyPassword(password,result.employeeInfo);
                audit('LoginFlow-Login-'+(verifyPassword?'Success':'Failed'));
				if(verifyPassword == false){
					result.isSuccess = false;
					result.errorMessage = ErrMsg_Invalid_Password;
					if(result.employeeInfo.Last_Failed_Login__c == null || minutesBetween(result.employeeInfo.Last_Failed_Login__c,Datetime.now()) < Limit_Failed_Login_Minutes){
						decimal Failed_Login_Attempts = (result.employeeInfo.Failed_Login_Attempts__c==null?0:result.employeeInfo.Failed_Login_Attempts__c) + 1;
						if(Failed_Login_Attempts >= Limit_Failed_Login_Attempts){
							update new Employee__c(Id=result.employeeInfo.Id,Last_Failed_Login__c=Datetime.now(),Failed_Login_Attempts__c=Failed_Login_Attempts,Status__c='Frozen');
                        }else{
                            update new Employee__c(Id=result.employeeInfo.Id,Last_Failed_Login__c=Datetime.now(),Failed_Login_Attempts__c=Failed_Login_Attempts);
                        }						
					}else{
						update new Employee__c(Id=result.employeeInfo.Id,Last_Failed_Login__c=Datetime.now(),Failed_Login_Attempts__c=1);
					}					
				}else{                    
                   sessionCache('employeeId',result.employeeInfo.Employee_Id__c);
                   sessionCache('hotelId',result.userInfo.Hotel_Id__c);
					update new Employee__c(Id=result.employeeInfo.Id,Last_login__c = Datetime.Now(),Last_Failed_Login__c=null,Failed_Login_Attempts__c=0);
					if(daysBetween(result.employeeInfo.Last_Password_Change__c,Datetime.now()) > Limit_Password_Change_Days){
						result.oneTimeToken = getOneTimeToken();
						update new Employee__c(Id=result.employeeInfo.Id,One_Time_Token__c = result.oneTimeToken);
						result.nextAction = 'setPasswordWithToken';
					}
				}
			}	
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public static EmployeeAuthenticateResult forgetPassword(String employeeId){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
			result = getInitResult('forgetPassword',employeeId);
            audit('LoginFlow-ForgetPassword');
			result.securityQuestion = result.employeeInfo.Security_Question__c;
			result.nextAction = 'forgetPasswordVerify';
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public static EmployeeAuthenticateResult forgetPasswordVerify(String employeeId,String securityQuestionAnswer){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
			result = getInitResult('forgetPasswordVerify',employeeId);
			Boolean verifyPassed = verifyPassword(securityQuestionAnswer,result.employeeInfo.Salt__c,result.employeeInfo.Security_Question_Answer__c);
			if(verifyPassed){
				result.oneTimeToken = getOneTimeToken();
				update new Employee__c(Id=result.employeeInfo.Id,One_Time_Token__c = result.oneTimeToken);
				result.nextAction = 'setPasswordWithToken';
			}else{                
				result.securityQuestion = result.employeeInfo.Security_Question__c;
				throw new EmployeeAuthenticateException('Invalid Security Question Answer');
			}			
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public static EmployeeAuthenticateResult setPasswordWithToken(String employeeId,String newPassword,String oneTimeToken){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
			result = getInitResult('setPasswordWithToken',employeeId);
            if(oneTimeToken == result.employeeInfo.One_Time_Token__c){
                audit('LoginFlow-SetPassword');
                HashedPassword hashPassword = hashPassword(newPassword);
                verifyPasswordHistory(newPassword,hashPassword,result.employeeInfo);
                update new Employee__c(Id=result.employeeInfo.Id
                                       ,Salt__c = hashPassword.hashSalt
                                       ,Password__c = hashPassword.hashPassword
                                       ,Last_Password_Change__c = Datetime.now()
                                       ,One_Time_Token__c=null
                                       ,One_Time_Token_Expiry_Time__c = null); 				
			}else{
				throw new EmployeeAuthenticateException(ErrMsg_PleaseLoginAgain);
			}			
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public static EmployeeAuthenticateResult setPasswordWithSecurityQuestion(String employeeId,String newPassword,String token,String newSecurityQuestion,String newSecurityQuestionAnswer){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
			result = getInitResult('setPasswordWithInit',employeeId);
			if(token == result.employeeInfo.One_Time_Token__c){
                audit('LoginFlow-SetPasswordWithSecurityQuestion');
                HashedPassword hashPassword = hashPassword(newPassword);
                verifyPasswordHistory(newPassword,hashPassword,result.employeeInfo);
                update new Employee__c(Id=result.employeeInfo.Id
                                       ,Salt__c = hashPassword.hashSalt
                                       ,Password__c = hashPassword.hashPassword
                                       ,Last_Password_Change__c = Datetime.now()
                                       ,One_Time_Token__c = null
                                       ,One_Time_Token_Expiry_Time__c = null
                                       ,Security_Question__c = newSecurityQuestion
                                       ,Security_Question_Answer__c = newSecurityQuestionAnswer
                                      ); 
			}else{
				throw new EmployeeAuthenticateException(ErrMsg_PleaseLoginAgain);
			}			
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public static EmployeeAuthenticateResult changePassword(String employeeId,String oldPassword,String newPassword,String newSecurityQuestion,String newSecurityQuestionAnswer){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		try{
			result = getInitResult('changePassword',employeeId);
			Boolean verifyPassword = verifyPassword(oldPassword,result.employeeInfo.Salt__c,result.employeeInfo.Password__c);
			if(verifyPassword == false){
				throw new EmployeeAuthenticateException('Invalid Password');
			}else{
                audit('ChangePassword');
				HashedPassword hashPassword = hashPassword(newPassword);
				update new Employee__c(Id=result.employeeInfo.Id
				,Salt__c = hashPassword.hashSalt
				,Password__c = hashPassword.hashPassword
				,Last_Password_Change__c = Datetime.now()
				,One_Time_Token__c = null
				,Security_Question__c = newSecurityQuestion
				,Security_Question_Answer__c = newSecurityQuestionAnswer
				); 
			}
		}catch(Exception ex){
			result.isSuccess = false;
			result.errorMessage = ex.getMessage();
		}	
		return result;
	}

	public class EmployeeAuthenticateException extends Exception {}

	public static EmployeeAuthenticateResult getInitResult(String action,String employeeId){
		EmployeeAuthenticateResult result = new EmployeeAuthenticateResult();
		result.action = action;
		result.userInfo = getUserInfo();
		result.employeeInfo = getEmployeeInfo(employeeId,result.userInfo.Hotel_Id__c);
		if(result.employeeInfo.Status__c != 'Active'){
			String status = String.IsBlank(result.employeeInfo.Status__c) ? 'Inactive' : result.employeeInfo.Status__c;
			throw new EmployeeAuthenticateException('Employee is '+status);
		}
        
        sessionCache('employeeId',result.employeeInfo.Employee_Id__c);
        sessionCache('hotelId',result.userInfo.Hotel_Id__c);
		return result;

	}

	private static User getUserInfo(){
		User userInfo = [SELECT Id,UserName,Hotel_Id__c FROM User WHERE Id=:UserInfo.getUserId()];
		return userInfo;
	}

	private static Employee__c getEmployeeInfo(String employeeId, String hotelId){
		List<Employee__c> listEmployee = [SELECT Id,Name,Employee_Id__c,Hotel__c,Status__c
                                          ,Salt__c,Password__c,Password_History__c
                                          ,One_Time_Token__c,One_Time_Token_Expiry_Time__c
                                          ,Security_Question__c,Security_Question_Answer__c
                                          ,Failed_Login_Attempts__c,Last_Failed_Login__c ,Last_Password_Change__c
                                          FROM Employee__c 
                                          WHERE Hotel__r.Hotel_Id__c =:hotelId and Employee_Id__c =:employeeId];
		if(listEmployee.isEmpty()){
			throw new EmployeeAuthenticateException('Invalid Employee Id');
		}
		return listEmployee[0];
	}
    
	public static Long minutesBetween(Datetime startDt, Datetime endDt) {
		if (startDt == null || endDt == null) {
			return null;
		}

		Long diffMillis = endDt.getTime() - startDt.getTime();

		return diffMillis / 60000;
	}

	public static Long daysBetween(Datetime startDt, Datetime endDt) {
		if (startDt == null || endDt == null) {
			return null;
		}
		Long diffMillis = endDt.getTime() - startDt.getTime();
		return diffMillis / 86400000;
	}

    private static HashedPassword hashPassword(String plainPassword) {
        return hashPassword(plainPassword,EncodingUtil.base64Encode(Crypto.generateAesKey(128)));
    }
    
    private static HashedPassword hashPassword(String plainPassword,String hashSalt) {
        HashedPassword result = new HashedPassword();
        result.createdAt = Datetime.now();
        Blob salt = String.IsBlank(hashSalt)? Crypto.generateAesKey(128) : EncodingUtil.base64Decode(hashSalt);
		Blob hash = crypto.generateMac('HmacSHA256',salt,Blob.valueOf(plainPassword));
        result.hashSalt = EncodingUtil.base64Encode(salt);
        result.hashPassword = EncodingUtil.base64Encode(hash);
        return result;
    }
	
    class HashedPassword{
        public String hashSalt;        
        public String hashPassword;
        public Datetime createdAt;
    }
    
	private static String getOneTimeToken(){
		return EncodingUtil.base64Encode(Crypto.generateAesKey(128));
	}
    
    public static void setDefaultPassword(Employee__c e){
        if(String.isNotBlank(e.Default_Password__c)){
            Datetime expires = Datetime.now();
            HashedPassword hp = hashPassword(e.Default_Password__c,EncodingUtil.base64Encode(Blob.valueOf(expires.formatGMT('yyyy-MM-dd hh:mm:ss'))));
            e.One_Time_Token__c = hp.hashPassword;
            e.One_Time_Token_Expiry_Time__c=expires;
            e.Default_Password__c = '';
        }
    }
    
    public static String setTempPassword(Id employeeId,Datetime expires){
        String tempPassword = getRandomString(10);
        HashedPassword hashPassword = hashPassword(tempPassword,EncodingUtil.base64Encode(Blob.valueOf(expires.formatGMT('yyyy-MM-dd hh:mm:ss'))));
        upsert new Employee__c(Id=employeeId,Status__c='Active',One_Time_Token__c=hashPassword.hashPassword,One_Time_Token_Expiry_Time__c=expires);
        return tempPassword;
    }
    
    private static Boolean verifyTempPassword(String inputPassword,Employee__c employee){
        return verifyTempPassword(inputPassword,employee.One_Time_Token_Expiry_Time__c,employee.One_Time_Token__c);
    }
    
    private static Boolean verifyTempPassword(String inputPassword,Datetime expires, String storedHashB64){
        Boolean verify = verifyPassword(inputPassword,EncodingUtil.base64Encode(Blob.valueOf(expires.formatGMT('yyyy-MM-dd hh:mm:ss'))),storedHashB64);
        if(verify && minutesBetween(Datetime.now() , expires) < 0){
            throw new EmployeeAuthenticateException(ErrMsg_Password_Expired);
        }
        return verify;
    }
    
    private static Boolean verifyPassword(String inputPassword,Employee__c employee){
        return verifyPassword(inputPassword,employee.Salt__c,employee.Password__c);
    }
    
    private static Boolean verifyPassword(String inputPassword, String storedSaltB64, String storedHashB64) {
        Blob salt = EncodingUtil.base64Decode(storedSaltB64);
		Blob inputHash = crypto.generateMac('HmacSHA256',salt,Blob.valueOf(inputPassword));
        return EncodingUtil.base64Encode(inputHash) == storedHashB64;
    }
    
    public static void verifyPasswordHistory(String inputPassword,HashedPassword newHashPassword,Employee__c employee){
        List<HashedPassword> listHashedPassword = null;
        if(String.IsNotBlank(employee.Password_History__c)){
            listHashedPassword = (List<HashedPassword>)Json.deserialize(employee.Password_History__c, List<HashedPassword>.class);
        }else{
            listHashedPassword = new List<HashedPassword>();
        }
        for(HashedPassword hp : listHashedPassword){
            if(verifyPassword(inputPassword,hp.hashSalt,hp.hashPassword)){
                throw new EmployeeAuthenticateException(ErrMsg_Limit_Password_Historys);
            }
        }
        listHashedPassword.add(newHashPassword);
        while(listHashedPassword.size() > Limit_Password_Historys){
            listHashedPassword.remove(0);
        }
        update new Employee__c(Id=employee.Id,Password_History__c = JSON.serialize(listHashedPassword));
    }

    public static String getEmployeeId(){
        return String.valueOf(sessionGet('employeeId'));
    }
    
    public static String getHotelId(){
        return String.valueOf(sessionGet('hotelId'));
    }
    
    public static String getAuditId(){
        return getEmployeeId()+'-'+getHotelId();
    }
    
    public static void audit(String action){
        audit(getAuditId(),action);
    }
    
    public static void audit(String AuditId,String action){        
        insert new UserLoginSession__c( 
            SessionID__c = 'Cache.Session.EmployeeAuthenticate',
            UserName__c = UserInfo.getUserName() , 
            LoginName__c = AuditId,
            Action__c = action
        );
    }
    
    public static void sessionCache(String key,Object value){
        Cache.Session.put('local.EmployeeAuthenticate.'+key, value);
    }
    
    public static Object sessionGet(String key){
        Cache.SessionPartition sessionPart = Cache.Session.getPartition('local.EmployeeAuthenticate');
        if(sessionPart.contains(key)){
            return sessionPart.get(key);
        }else{
            return null;
        }        
    }
    
    public static EmployeeSession getEmployeeSession(){
		EmployeeSession es = new EmployeeSession();
        es.user = [SELECT Id,Name,UserName,Profile.Name,Hotel_Id__c FROM User WHERE Id=:UserInfo.getUserId()][0];
        es.employeeId = getEmployeeId();
		return es;        
    }
    
    public class EmployeeSession{
        @AuraEnabled
        public User user{get;set;}
        @AuraEnabled
        public String hotelId{get{return user.Hotel_Id__c;}}
        @AuraEnabled
		public String employeeId{get;set;}
        @AuraEnabled
        public String auditId{get{return hotelId+'-'+employeeId;}}
        @AuraEnabled
        public String loginUrl{get{return Network.getLoginUrl(Network.getNetworkId());}}
        @AuraEnabled
        public Boolean relogin{get{return String.IsNotBlank(user.Hotel_Id__c) && String.IsBlank(employeeId);}}
    }
    
	public class EmployeeAuthenticateResult{
		@AuraEnabled
		public String action{get;set;}
		public User userInfo{get;set;}
		public Employee__c employeeInfo{get;set;}
		@AuraEnabled
		public String nextAction{get;set;}
		@AuraEnabled
		public Boolean isSuccess{get;set;}
		@AuraEnabled
		public String errorMessage{get;set;}
		@AuraEnabled
		public String oneTimeToken{get;set;}
		@AuraEnabled
		public String securityQuestion{get;set;}
		public EmployeeAuthenticateResult(){
			isSuccess = true;
		}
	}
    
    private static final String CHARACTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!$%#@';
    private static final Integer NUMBER_OF_POSSIBILITIES = CHARACTERS.length();
    public static String getRandomString(Integer length) {
        String result = '';
        for (Integer i = 0; i < length; i++) {
            Integer random = getRandomNumber(NUMBER_OF_POSSIBILITIES - 1);
            result += CHARACTERS.substring(random, random + 1);
        }
        return result;
    }
    public static Integer getRandomNumber(Integer maxValue) {
        Integer size = maxValue + 1;
        Double randomDouble = Math.random() * size;
        return randomDouble.intValue();
    }

}
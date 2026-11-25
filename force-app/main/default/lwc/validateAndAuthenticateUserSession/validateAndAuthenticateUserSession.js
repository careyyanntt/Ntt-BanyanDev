import { LightningElement,api,track } from 'lwc';
import AuthenticateAction   from "c/modalAuthenticateScreen";
import validateSession      from '@salesforce/apex/UserSessionController.validateAndLogUserSession';
import getSession           from '@salesforce/apex/UserSessionController.getUserLoginSession';
import { ShowToastEvent }   from 'lightning/platformShowToastEvent';


export default class ValidateAndAuthenticateUserSession extends LightningElement {
    @api currentSession;
    @api actionName;
    @api isLoading;
    @api isNeededAuthenticate;
    @api session;
    @api isShowHomePageResult;

    connectedCallback() {
        this.isLoading = true;
        this.isShowHomePageResult = false;
        // console.log('action page :',this.actionName);

        validateSession({actionSession:this.actionName}).then( result => {
            // console.log('result :',result);
            if(result.isSessionAuthenticate){
                this.isNeededAuthenticate = false;
                getSession().then(session =>{
                    this.session = session;
                    // console.log('session ' , session);
                    this.isShowHomePageResult = this.actionName === 'Home';
                })

            }else{
                this.showAuthenticateScreen(); 
            }
            this.isLoading = false;
        });
    }
    async showAuthenticateScreen() {
        const result = await AuthenticateAction.open();
        if(result?.isSuccess){
            // console.log('authentication pass');
        }else{
            this.showAuthenticateScreen();
        }
    }
    redirect(recordId) {
        window.open('/'+recordId,'_self');
    }
    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }
}
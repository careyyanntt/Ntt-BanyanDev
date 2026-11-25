import { LightningElement } from 'lwc';
import EnrollmentAction from "c/membershipEnrollment";
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';


export default class EmployeePortalQuickAction extends LightningElement {


    async handleEnrollmentClick() {
        // console.log('open modal');
        const result = await EnrollmentAction.open({label:'Enrollment Member'});
        // console.log(result);
        // console.log('close modal');
        if(result?.recordId){
            this.redirect(result.recordId);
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
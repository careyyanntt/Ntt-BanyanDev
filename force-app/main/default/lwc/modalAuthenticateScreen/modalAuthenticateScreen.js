import { api,track } from 'lwc';
import LightningModal from 'lightning/modal';
import LightningToast  from 'lightning/toast';
import setLoginSession from '@salesforce/apex/UserSessionController.setUserLoginSession';


export default class ModalAuthenticateScreen extends LightningModal {
    @api isLoaded;
    @track formData = {
        HotelId:'',
        EmployeeId:''
    }

    saveData() {
        this.isLoaded = true;
        let isValid = this.validateRequireField();
        if(isValid){
            setLoginSession({'userLogName':this.formData.EmployeeId}).then(result => {
                if(result.isSessionAuthenticate){
                    this.displayToast('success', 'Success', result.message);
                    this.closeModal(true);
                }else{
                    this.displayToast('error',  'Error', result.message);
                }
                this.isLoaded = false;
            })
        }
        this.isLoaded = false;
    }
    validateRequireField(){
        let isValid = true;
        const inputFields = this.template.querySelectorAll('lightning-input, lightning-combobox');

        inputFields.forEach(field => {
            if (!field.checkValidity()) {
                field.reportValidity(); // Show error message
                isValid = false;
            }
        });
        return isValid;
    }
    onchangevalue(event){
        const value = event.target.value;
        const fieldName = event.target.name;
        this.formData[fieldName] = value;
    }
    displayToast(variant, title, message){
        LightningToast.show(
            {   
                variant: variant,
                label: title,
                message:message
              }
        );
    }
    closeModal(){
        this.close({ isSuccess: true });
    }

}
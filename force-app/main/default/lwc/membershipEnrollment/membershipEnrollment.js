import { api,track } from 'lwc';
import LightningModal from 'lightning/modal';
import getInitData from '@salesforce/apex/CustomerMembershipDetail.getInitFormData';
import enrollMembership from '@salesforce/apex/CustomerMembershipDetail.enrollmembership';
import LightningToast  from 'lightning/toast';
import { NavigationMixin } from 'lightning/navigation';


export default class MembershipEnrollment extends LightningModal {
  @api guestEmail;
  @api guestId;
  @track isLoaded;
  // formData is utilized for saving current form values
  @track formData = {
    HotelId:'',
    EmployeeId:'',
    ProgramId:'',
    FirstName:'',
    LastName:'',
    Phone:'',
    Email:'',
    BirthDate:'',
    WrittenLanguage:'',
    NativeLanguage:'',
    Address:'',
    City:'',
    Country:'',
    PostalCode:''
  };
  @api session;
  @api picklistOption; 
  failureType = null;
  saveStatus = {};
  saveInProcess = false;
  disableClose = false;
  @track isButtonDisabled = false;
  @track isProcessing = false;
  activeSections = ['Programs', 'Customer', 'Address','Contact','HotelInfo'];


  connectedCallback() {
    this.isLoaded = true;
    getInitData().then( data =>{
      this.formData = data.formRequest;
      this.formData.HotelId = data.session.hotel.Name;
      this.formData.EmployeeId = data.session.loginName;
      this.session = data.session;
      this.picklistOption = data.options;
      this.isLoaded = false;
    })
  }

  saveData() {
    // show spinner + disable submit immediately
    this.isProcessing = true;
    this.isButtonDisabled = true;
    this.formData.HotelId = this.session && this.session.hotel ? this.session.hotel.Hotel_Id__c : this.formData.HotelId;

    // allow the browser to render the spinner/disabled state before running validation/server call
    Promise.resolve().then(() => {
      const isValid = this.validateRequireField();
      if (!isValid) {
        // validation failed - hide spinner and re-enable button
        this.isProcessing = false;
        this.isButtonDisabled = false;
        return;
      }

      // call server-side apex method and only reset flags in finally()
      enrollMembership({ enrollRequest: this.formData })
        .then(result => {
          if (result.success) {
            this.displayToast('success', 'Success', 'Enrollment successful. Member ID: ' + result.loyaltyMemberId);
            this.closeModal(result.id);
          } else {
            const errorMsg = result.errors && result.errors.length > 0 ? result.errors[0] : 'An unexpected error occurred.';
            this.displayToast('error', 'Error', errorMsg);
          }
        })
        .catch(error => {
          const msg = error?.body?.message || error?.message || 'An unexpected error occurred.';
          this.displayToast('error', 'Error', msg);
        })
        .finally(() => {
          // always reset UI state when backend processing finishes
          this.isProcessing = false;
          this.isButtonDisabled = false;
        });
    });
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
  handleChangePicklist(event){
    const value = event.detail.value;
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

  clearFormdata(){
    this.formdata = {
      HotelId:'',
      EmployeeId:'',
      ProgramId:'',
      FirstName:'',
      LastName:'',
      Phone:'',
      Email:'',
      BirthDate:'',
      WrittenLanguage:'',
      NativeLanguage:'',
      Address:'',
      City:'',
      Country:'',
      PostalCode:''
    };
  }
  handleCloseClick() {
    this.close('canceled');
  }

  closeModal(recordId) {
       
        this.close({ recordId: recordId });
    }
}
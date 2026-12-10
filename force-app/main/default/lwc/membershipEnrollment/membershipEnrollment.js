import { api, track } from 'lwc';
import LightningModal from 'lightning/modal';
import getInitData from '@salesforce/apex/CustomerMembershipDetail.getInitFormData';
import enrollMembership from '@salesforce/apex/CustomerMembershipDetail.enrollmembership';
import LightningToast from 'lightning/toast';

const INVALID_PHONE_MESSAGE = 'Phone number is invalid';

// Keys are the *normalized* stored value of Account.Country__c (country full name, lower-cased).
// dialCode carries the leading '+' so stored / compared values are in the
// same "+<code><national>" shape the user types.
const COUNTRY_PHONE_RULES = {
    'australia':                                                  { dialCode: '+61',  nationalLengths: [9] },
    'brunei darussalam':                                          { dialCode: '+673', nationalLengths: [7] },
    'cambodia':                                                   { dialCode: '+855', nationalLengths: [8, 9] },
    'china':                                                      { dialCode: '+86',  nationalLengths: [10, 11] },
    'hong kong':                                                  { dialCode: '+852', nationalLengths: [8] },
    'india':                                                      { dialCode: '+91',  nationalLengths: [10] },
    'indonesia':                                                  { dialCode: '+62',  nationalLengths: [9, 10, 11, 12] },
    'japan':                                                      { dialCode: '+81',  nationalLengths: [10] },
    'korea (the republic of)':                                    { dialCode: '+82',  nationalLengths: [9, 10] },
    "lao people's democratic republic (the)":                     { dialCode: '+856', nationalLengths: [8, 9] },
    'macao':                                                      { dialCode: '+853', nationalLengths: [8] },
    'malaysia':                                                   { dialCode: '+60',  nationalLengths: [9, 10] },
    'myanmar':                                                    { dialCode: '+95',  nationalLengths: [8, 9, 10] },
    'new zealand':                                                { dialCode: '+64',  nationalLengths: [8, 9, 10] },
    'philippines (the)':                                          { dialCode: '+63',  nationalLengths: [10] },
    'singapore':                                                  { dialCode: '+65',  nationalLengths: [8] },
    'taiwan (province of china)':                                 { dialCode: '+886', nationalLengths: [9] },
    'thailand':                                                   { dialCode: '+66',  nationalLengths: [9] },
    'united kingdom of great britain and northern ireland (the)': { dialCode: '+44',  nationalLengths: [10] },
    'united states of america (the)':                             { dialCode: '+1',   nationalLengths: [10] },
    'viet nam':                                                   { dialCode: '+84',  nationalLengths: [9, 10] }
};

// Tolerates legacy / hand-typed values.
const COUNTRY_ALIASES = {
    'brunei':         'brunei darussalam',
    'korea':          'korea (the republic of)',
    'south korea':    'korea (the republic of)',
    'laos':           "lao people's democratic republic (the)",
    'macau':          'macao',
    'philippines':    'philippines (the)',
    'taiwan':         'taiwan (province of china)',
    'uk':             'united kingdom of great britain and northern ireland (the)',
    'united kingdom': 'united kingdom of great britain and northern ireland (the)',
    'usa':            'united states of america (the)',
    'united states':  'united states of america (the)',
    'vietnam':        'viet nam'
};

function normalizeCountry(country) {
    return String(country || '')
        .trim()
        .toLowerCase()
        .replace(/\s+/g, ' ');
}

function resolvePhoneRule(country) {
    const key = normalizeCountry(country);
    if (!key) {
        return null;
    }
    return COUNTRY_PHONE_RULES[COUNTRY_ALIASES[key] || key] || null;
}

/**
 * Normalises a user-typed phone number into "+<dialCode><nationalDigits>" form:
 *   - trims whitespace
 *   - removes spaces, dashes and parentheses
 *   - keeps the leading '+' untouched
 * Other characters (letters, extra '+' inside the number, etc.) are left alone
 * so the /^\+[0-9]+$/ regex rejects them instead of the normaliser silently
 * repairing invalid input.
 */
function normalizePhone(phone) {
    return String(phone || '')
        .trim()
        .replace(/[\s\-()]/g, '');
}

export default class MembershipEnrollment extends LightningModal {
  @api guestEmail;
  @api guestId;
  @track isLoaded;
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
    }).catch(error => {
      this.isLoaded = false;
      this.displayToast('error', 'Error', error?.body?.message || error?.message || 'Failed to load enrollment form.');
    });
  }

  saveData() {
    this.isProcessing = true;
    this.isButtonDisabled = true;
    this.formData.HotelId = this.session && this.session.hotel ? this.session.hotel.Hotel_Id__c : this.formData.HotelId;

    Promise.resolve()
      .then(() => {
        const isValid = this.validateRequireField();
        if (!isValid) {
          this.isProcessing = false;
          this.isButtonDisabled = false;
          return;
        }

        return enrollMembership({ enrollRequest: this.formData })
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
            this.isProcessing = false;
            this.isButtonDisabled = false;
          });
      })
      .catch(error => {
        // Catch-all: validateRequireField (or anything else) throwing must not
        // become an "Uncaught (in promise)" in the browser console.
        this.isProcessing = false;
        this.isButtonDisabled = false;
        const msg = error?.body?.message || error?.message || 'An unexpected error occurred.';
        this.displayToast('error', 'Error', msg);
      });
  }

  /**
   * Validates Phone against the selected Country / Area.
   * On failure shows a toast (no inline field error) and returns false.
   *
   * Rules (mirrors Apex CustomerMembershipDetail.validatePhoneByCountry):
   *   1) a leading '+' followed by digits only
   *   2) starts with the country's dialling code (e.g. '+86')
   *   3) national (dialCode-stripped) length matches one of the allowed lengths
   * A Country without a configured rule is rejected (strict mode).
   * Blank is allowed (Phone is optional).
   */
  validatePhoneByCountry() {
    const raw = this.formData.Phone || '';
    if (!raw.trim()) {
      return true;   // Phone is optional
    }

    const phone = normalizePhone(raw);
    if (!/^\+[0-9]+$/.test(phone)) {
      this.displayToast('error', 'Error', INVALID_PHONE_MESSAGE);
      return false;
    }

    const rule = resolvePhoneRule(this.formData.Country);
    if (!rule) {
      this.displayToast('error', 'Error', INVALID_PHONE_MESSAGE);
      return false;
    }

    // Defensive: guarantee dialCode is a non-empty string before touching .length,
    // so a malformed rule entry can never throw "length is not a function".
    const dialCode = String(rule.dialCode || '');
    if (!dialCode) {
      this.displayToast('error', 'Error', INVALID_PHONE_MESSAGE);
      return false;
    }

    if (!phone.startsWith(dialCode)) {
      this.displayToast('error', 'Error', INVALID_PHONE_MESSAGE);
      return false;
    }

    const nationalLength = phone.substring(dialCode.length).length;
    if (!rule.nationalLengths.includes(nationalLength)) {
      this.displayToast('error', 'Error', INVALID_PHONE_MESSAGE);
      return false;
    }

    return true;
  }

  validateRequireField(){
    let isValid = true;

    if (!this.validatePhoneByCountry()) {
      isValid = false;
    }

    // Only base-input-like components expose checkValidity / reportValidity.
    // Skipping unknowns keeps the outer promise from rejecting with a TypeError.
    const inputFields = this.template.querySelectorAll('lightning-input, lightning-combobox, lightning-select');
    inputFields.forEach(field => {
      if (typeof field.checkValidity !== 'function') {
        return;
      }
      if (!field.checkValidity()) {
        if (typeof field.reportValidity === 'function') {
          field.reportValidity();
        }
        isValid = false;
      }
    });
    return isValid;
  }

  onchangevalue(event){
    const value = event.target.value;
    const fieldName = event.target.name;
    this.formData[fieldName] = value;
    // No live phone validation - toast only fires on Submit
    // (avoids a toast storm while the user is still typing).
  }

  handleChangePicklist(event){
    const value = event.detail.value;
    const fieldName = event.target.name;
    this.formData[fieldName] = value;
  }

  displayToast(variant, title, message){
    try {
      LightningToast.show({ variant, label: title, message });
    } catch (e) {
      // Swallow toast infrastructure errors - never block the flow for a toast.
    }
  }

  clearFormdata(){
    this.formdata = {
      HotelId:'', EmployeeId:'', ProgramId:'',
      FirstName:'', LastName:'', Phone:'', Email:'', BirthDate:'',
      WrittenLanguage:'', NativeLanguage:'', Address:'', City:'',
      Country:'', PostalCode:''
    };
  }

  handleCloseClick() {
    this.close('canceled');
  }

  closeModal(recordId) {
    this.close({ recordId: recordId });
  }
}
import { api,track } from 'lwc';
import LightningModal from 'lightning/modal';
import LightningToast  from 'lightning/toast';
import genVC from '@salesforce/apex/VoucherController.generateVerificationCode';
import redeemVoucher from '@salesforce/apex/VoucherController.redeemVoucher';


export default class CustomerVoucherRedemption extends LightningModal {
    @api voucherId;
    @api isLoaded;
    @track code = {
        digit1 : '',
        digit2 : '',
        digit3 : '',
        digit4 : ''
    };

    //new added 2026-09-14
    @track countdownText = '';
    @track showCountdown = false;
    @track showTip = false;
    @track tipMessage = '';
    countDownTimer; 
    DEFAULT_PIN_EXPIRE_SEC = 900;
    isCountdownCalibrated = false;

    connectedCallback() {
        this.isLoaded = true;
        // console.log('voucher ',this.voucherId);
        //new added
        // console.log("=== connectedCallback RUN, new version loaded ===");
        this.showCountdown = true;
        this.isCountdownCalibrated = false;

        const tempExpireTs = Date.now() + this.DEFAULT_PIN_EXPIRE_SEC * 1000;
        this.startCountdown(tempExpireTs);


        this.loadPinInfo();
        //genVC({'voucherId':this.voucherId}).then( result =>{
        //    console.log('generate ');
        //    if(result.isSuccess){
        //        this.displayToast('info','Notice',result.message);
        //    }else{
        //        this.displayToast('error','Error!',result.message);
        //    }
            
            // this.isLoaded = false;
        //})
        this.isLoaded = false;
    }

    //new added 
    loadPinInfo() {
        genVC({'voucherId':this.voucherId}).then( result =>{
            // console.log('generate result', result);
            if(result.isSuccess){
                
                this.showTip = true;
                this.tipMessage = result.message;
                if(result.expireDateTime){
                    const expireTs = new Date(result.expireDateTime).getTime();
                    this.isCountdownCalibrated = true;
                    this.startCountdown(expireTs);
                }
            }else{
                this.showTip = true;
                this.tipMessage = result.message;
                this.showCountdown = false;
                if(this.countDownTimer){
                    clearInterval(this.countDownTimer);
                }
            }
        }).catch(err=>{
            this.displayToast('error','Error!',err.body?.message || 'Failed to retrieve PIN');
            this.showCountdown = false;
            if(this.countDownTimer){
                clearInterval(this.countDownTimer);
            }
        })
    }


    startCountdown(expireTimestamp) {
       
        if(this.countDownTimer) {
            clearInterval(this.countDownTimer);
        }
        
        this.showCountdown = true;

        this.countDownTimer = setInterval(() => {
            const now = Date.now();
            const diffMs = expireTimestamp - now;

            if(diffMs <= 0) {
                
                clearInterval(this.countDownTimer);
                this.showCountdown = false;
                this.countdownText = '';
                this.tipMessage = 'PIN expired. You may request a new PIN.';
                return;
            }
            const totalSeconds = Math.floor(diffMs / 1000);
            const min = Math.floor(totalSeconds / 60);
            const sec = totalSeconds % 60;
            this.countdownText = `${String(min).padStart(2,'0')}:${String(sec).padStart(2,'0')}`;
        },1000);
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
    handleRedeem(){
        let verifyCode = ''+this.code.digit1+this.code.digit2+this.code.digit3+this.code.digit4;
        // console.log('verify code ',verifyCode);
        redeemVoucher({'voucherId':this.voucherId,'verifyCode':verifyCode}).then( result => {
            if(result.isSuccess){
                this.displayToast('success','Redemption Success',result.message);
                //new added 2026-09-14
                if(this.countDownTimer){
                    clearInterval(this.countDownTimer);
                }
                this.close({'isSuccess':true});
            }else{
                this.displayToast('error','Redemption Denied',result.message);
            }
        });
    }
    onchangevalue(event){
        const value = event.target.value;
        const fieldName = event.target.name;
        this.code[fieldName] = value+'';
    }
    handleCloseClick() {
        //new added 2026-09-14
        if(this.countDownTimer){
            clearInterval(this.countDownTimer);
        }
        this.close('canceled');
    }
    closeModal() {
        this.close('success');
    }

    disconnectedCallback() {
        if(this.countDownTimer){
            clearInterval(this.countDownTimer);
        }
    }

    getDigitInput(index) {
        return this.template.querySelector(`input[data-index="${index}"]`);
    }

    focusDigit(index) {
        const input = this.getDigitInput(index);
        if (input) {
            input.focus();
            try {
                input.select();
            } catch (e) {
                // ignore
            }
        }
    }

    handleFocus(event) {
        event.target.select();
    }

    handleInput(event) {
        const input = event.target;
        const index = Number(input.dataset.index);

        let value = (input.value || '').replace(/[^0-9]/g, '');

        if (value.length > 1) {
            value = value.slice(-1);
        }
        input.value = value;

        this.code[`digit${index}`] = value;

        if (value.length === 1 && index < 4) {
            this.focusDigit(index + 1);
        }
    }

    /** backspace and left right arrow */
    handleKeyDown(event) {
        const input = event.target;
        const index = Number(input.dataset.index);

        if (event.key === 'Backspace' && !input.value && index > 1) {
            event.preventDefault();
            const prev = this.getDigitInput(index - 1);
            if (prev) {
                prev.value = '';
                this.code[`digit${index - 1}`] = '';
                prev.focus();
                prev.select();
            }
        } else if (event.key === 'ArrowLeft' && index > 1) {
            event.preventDefault();
            this.focusDigit(index - 1);
        } else if (event.key === 'ArrowRight' && index < 4) {
            event.preventDefault();
            this.focusDigit(index + 1);
        }
    }

    /** paste PIN */
    handlePaste(event) {
        const clipboard = event.clipboardData || window.clipboardData;
        if (!clipboard) return;

        const text = clipboard.getData('text') || '';
        const digits = text.replace(/[^0-9]/g, '');

        if (digits.length > 1) {
            event.preventDefault();
            const startIndex = Number(event.target.dataset.index);

            for (let i = 0; i < digits.length && startIndex + i <= 4; i++) {
                const idx = startIndex + i;
                const box = this.getDigitInput(idx);
                if (box) {
                    box.value = digits[i];
                    this.code[`digit${idx}`] = digits[i];
                }
            }

            const nextIdx = Math.min(startIndex + digits.length, 4);
            this.focusDigit(nextIdx);
        }
    }
}
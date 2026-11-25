trigger VisaBatchUploadLineItemTrigger on VisaBatchUploadLineItem__c (before insert) {
    new VisaBatchUploadLineItemTriggerHandler().run();
}
({
    init: function(component, event, helper) {
        var recordId = component.get("v.recordId");
        console.log("🔥 Aura level RecordId is:", recordId);
        
        if (recordId) {
            setTimeout(function() {
                var lwcCmp = component.find("lwcCmp");
                if (lwcCmp) {
                    lwcCmp.initRecordId(recordId);
                }
            }, 300);
        }
    },
    handleClose: function(component, event, helper) {
        $A.get("e.force:closeQuickAction").fire();
        $A.get("e.force:refreshView").fire();
    }
})
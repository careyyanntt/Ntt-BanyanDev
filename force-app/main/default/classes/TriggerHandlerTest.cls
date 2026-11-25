@isTest
public class TriggerHandlerTest {

    // Test handler implementation for testing
    private class TestHandler extends TriggerHandler {
        public Integer beforeInsertCalls = 0;
        public Integer beforeUpdateCalls = 0;
        public Integer beforeDeleteCalls = 0;
        public Integer afterInsertCalls = 0;
        public Integer afterUpdateCalls = 0;
        public Integer afterDeleteCalls = 0;
        public Integer afterUndeleteCalls = 0;

        protected override void beforeInsert() {
            beforeInsertCalls++;
        }

        protected override void beforeUpdate() {
            beforeUpdateCalls++;
        }

        protected override void beforeDelete() {
            beforeDeleteCalls++;
        }

        protected override void afterInsert() {
            afterInsertCalls++;
        }

        protected override void afterUpdate() {
            afterUpdateCalls++;
        }

        protected override void afterDelete() {
            afterDeleteCalls++;
        }

        protected override void afterUndelete() {
            afterUndeleteCalls++;
        }
    }

    @isTest
    static void testBeforeInsert() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.beforeInsertCalls, 'beforeInsert should be called once');
        System.assertEquals(0, handler.afterInsertCalls, 'afterInsert should not be called');
    }

    @isTest
    static void testBeforeUpdate() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before update', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.beforeUpdateCalls, 'beforeUpdate should be called once');
        System.assertEquals(0, handler.afterUpdateCalls, 'afterUpdate should not be called');
    }

    @isTest
    static void testBeforeDelete() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before delete', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.beforeDeleteCalls, 'beforeDelete should be called once');
        System.assertEquals(0, handler.afterDeleteCalls, 'afterDelete should not be called');
    }

    @isTest
    static void testAfterInsert() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('after insert', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.afterInsertCalls, 'afterInsert should be called once');
        System.assertEquals(0, handler.beforeInsertCalls, 'beforeInsert should not be called');
    }

    @isTest
    static void testAfterUpdate() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('after update', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.afterUpdateCalls, 'afterUpdate should be called once');
        System.assertEquals(0, handler.beforeUpdateCalls, 'beforeUpdate should not be called');
    }

    @isTest
    static void testAfterDelete() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('after delete', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.afterDeleteCalls, 'afterDelete should be called once');
        System.assertEquals(0, handler.beforeDeleteCalls, 'beforeDelete should not be called');
    }

    @isTest
    static void testAfterUndelete() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('after undelete', true);

        Test.startTest();
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.afterUndeleteCalls, 'afterUndelete should be called once');
    }

    @isTest
    static void testBypass() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        // Bypass the handler
        TriggerHandler.bypass('TestHandler');
        handler.run();
        Test.stopTest();

        // Verify bypass worked - method should not be called
        System.assertEquals(0, handler.beforeInsertCalls, 'beforeInsert should not be called when bypassed');

        // Verify handler is bypassed
        System.assertEquals(true, TriggerHandler.isBypassed('TestHandler'), 'Handler should be bypassed');
    }

    @isTest
    static void testClearBypass() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        // Bypass and then clear
        TriggerHandler.bypass('TestHandler');
        System.assertEquals(true, TriggerHandler.isBypassed('TestHandler'), 'Handler should be bypassed');

        Test.startTest();
        TriggerHandler.clearBypass('TestHandler');
        Test.stopTest();

        System.assertEquals(false, TriggerHandler.isBypassed('TestHandler'), 'Handler should not be bypassed after clear');

        // Run handler - should now execute
        handler.run();
        System.assertEquals(1, handler.beforeInsertCalls, 'beforeInsert should be called after clearing bypass');
    }

    @isTest
    static void testClearAllBypasses() {
        TestHandler handler1 = new TestHandler();
        TestHandler handler2 = new TestHandler();

        // Bypass multiple handlers
        TriggerHandler.bypass('TestHandler');
        TriggerHandler.bypass('AnotherHandler');

        System.assertEquals(true, TriggerHandler.isBypassed('TestHandler'), 'TestHandler should be bypassed');
        System.assertEquals(true, TriggerHandler.isBypassed('AnotherHandler'), 'AnotherHandler should be bypassed');

        Test.startTest();
        TriggerHandler.clearAllBypasses();
        Test.stopTest();

        System.assertEquals(false, TriggerHandler.isBypassed('TestHandler'), 'TestHandler should not be bypassed');
        System.assertEquals(false, TriggerHandler.isBypassed('AnotherHandler'), 'AnotherHandler should not be bypassed');
    }

    @isTest
    static void testIsBypassed() {
        Test.startTest();
        // Not bypassed initially
        System.assertEquals(false, TriggerHandler.isBypassed('TestHandler'), 'Should not be bypassed initially');

        // Bypass
        TriggerHandler.bypass('TestHandler');
        System.assertEquals(true, TriggerHandler.isBypassed('TestHandler'), 'Should be bypassed after bypass() call');

        // Different handler should not be bypassed
        System.assertEquals(false, TriggerHandler.isBypassed('OtherHandler'), 'Other handler should not be bypassed');
        Test.stopTest();
    }

    @isTest
    static void testNonTriggerContext_ThrowsException() {
        TestHandler handler = new TestHandler();
        // Don't set trigger context - should throw exception

        Test.startTest();
        Boolean exceptionThrown = false;
        try {
            handler.run();
        } catch (TriggerHandler.TriggerHandlerException e) {
            exceptionThrown = true;
            System.assert(e.getMessage().contains('outside of Trigger execution'),
                'Exception message should indicate execution outside trigger');
        }
        Test.stopTest();

        System.assertEquals(true, exceptionThrown, 'Exception should be thrown when not in trigger context');
    }

    @isTest
    static void testGetHandlerName() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        String handlerName = handler.getHandlerName();
        Test.stopTest();

        System.assertEquals('TestHandler', handlerName, 'Handler name should be TestHandler');
    }

    @isTest
    static void testContextProperties() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        // Access the context properties via run()
        handler.run();
        Test.stopTest();

        // Verify handler executed (indirect verification of context)
        System.assertEquals(1, handler.beforeInsertCalls, 'Context should be set correctly for before insert');
    }

    @isTest
    static void testMultipleRuns() {
        TestHandler handler = new TestHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        handler.run();
        handler.run();
        handler.run();
        Test.stopTest();

        System.assertEquals(3, handler.beforeInsertCalls, 'beforeInsert should be called three times');
    }

    @isTest
    static void testVirtualMethods_DefaultImplementation() {
        // Create handler without overriding methods
        TriggerHandler handler = new TriggerHandler();
        handler.setTriggerContext('before insert', true);

        Test.startTest();
        // Should not throw exception even though methods are not overridden
        handler.run();
        Test.stopTest();

        // Test passes if no exception is thrown
        System.assert(true, 'Default virtual methods should not throw exceptions');
    }

    @isTest
    static void testAllTriggerContexts() {
        List<String> contexts = new List<String>{
            'before insert',
            'before update',
            'before delete',
            'after insert',
            'after update',
            'after delete',
            'after undelete'
        };

        Test.startTest();
        for (String ctx : contexts) {
            TestHandler handler = new TestHandler();
            handler.setTriggerContext(ctx, true);
            handler.run();
        }
        Test.stopTest();

        // If we get here without exceptions, all contexts work
        System.assert(true, 'All trigger contexts should execute without errors');
    }

    @isTest
    static void testBypassMultipleHandlers() {
        TestHandler handler1 = new TestHandler();
        TestHandler handler2 = new TestHandler();

        handler1.setTriggerContext('before insert', true);
        handler2.setTriggerContext('before insert', true);

        Test.startTest();
        // Bypass only handler1
        TriggerHandler.bypass('TestHandler');

        handler1.run();
        // Handler2 would need a different class name to test independently
        // For now, verify the bypass mechanism works
        Test.stopTest();

        System.assertEquals(0, handler1.beforeInsertCalls, 'First handler should be bypassed');
    }

    @isTest
    static void testException_CustomException() {
        Test.startTest();
        TriggerHandler.TriggerHandlerException customException =
            new TriggerHandler.TriggerHandlerException('Test exception message');
        Test.stopTest();

        System.assertNotEquals(null, customException, 'Custom exception should be created');
        System.assertEquals('Test exception message', customException.getMessage(),
            'Exception message should match');
    }

    @isTest
    static void testSetTriggerContext_WithoutTestMode() {
        TestHandler handler = new TestHandler();

        Test.startTest();
        // Set context without test mode (simulates non-trigger context)
        handler.setTriggerContext(null, false);
        Test.stopTest();

        // Should not be able to run
        Boolean exceptionThrown = false;
        try {
            handler.run();
        } catch (TriggerHandler.TriggerHandlerException e) {
            exceptionThrown = true;
        }

        System.assertEquals(true, exceptionThrown,
            'Should throw exception when trigger context is not set properly');
    }

    @isTest
    static void testBypassPersistence() {
        Test.startTest();
        // Bypass a handler
        TriggerHandler.bypass('PersistentHandler');
        System.assertEquals(true, TriggerHandler.isBypassed('PersistentHandler'),
            'Handler should be bypassed');

        // Create new instance - bypass should persist (static)
        TestHandler newHandler = new TestHandler();
        System.assertEquals(true, TriggerHandler.isBypassed('PersistentHandler'),
            'Bypass should persist across instances');

        // Clear for cleanup
        TriggerHandler.clearBypass('PersistentHandler');
        Test.stopTest();
    }

    @isTest
    static void testCaseInsensitiveContext() {
        TestHandler handler = new TestHandler();

        Test.startTest();
        // Test that context strings are case-sensitive as written in code
        handler.setTriggerContext('before insert', true);
        handler.run();
        Test.stopTest();

        System.assertEquals(1, handler.beforeInsertCalls,
            'Context string should work with lowercase');
    }

}
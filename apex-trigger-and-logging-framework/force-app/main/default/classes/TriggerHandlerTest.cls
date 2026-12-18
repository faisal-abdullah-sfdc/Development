@IsTest
private class TriggerHandlerTest {

    /** Minimal handler that records which event ran. */
    private class RecordingHandler extends TriggerHandler {
        public String lastEvent;

        protected override void beforeInsert() { this.lastEvent = 'beforeInsert'; }
        protected override void beforeUpdate() { this.lastEvent = 'beforeUpdate'; }
        protected override void beforeDelete() { this.lastEvent = 'beforeDelete'; }
        protected override void afterInsert() { this.lastEvent = 'afterInsert'; }
        protected override void afterUpdate() { this.lastEvent = 'afterUpdate'; }
        protected override void afterDelete() { this.lastEvent = 'afterDelete'; }
        protected override void afterUndelete() { this.lastEvent = 'afterUndelete'; }
    }

    private static RecordingHandler handlerFor(System.TriggerOperation operation) {
        RecordingHandler handler = new RecordingHandler();
        ((TriggerHandler) handler).setTriggerContext(operation);
        return handler;
    }

    @IsTest
    static void routesEachTriggerEventToItsMethod() {
        Map<System.TriggerOperation, String> expected = new Map<System.TriggerOperation, String>{
            System.TriggerOperation.BEFORE_INSERT => 'beforeInsert',
            System.TriggerOperation.BEFORE_UPDATE => 'beforeUpdate',
            System.TriggerOperation.BEFORE_DELETE => 'beforeDelete',
            System.TriggerOperation.AFTER_INSERT => 'afterInsert',
            System.TriggerOperation.AFTER_UPDATE => 'afterUpdate',
            System.TriggerOperation.AFTER_DELETE => 'afterDelete',
            System.TriggerOperation.AFTER_UNDELETE => 'afterUndelete'
        };

        for (System.TriggerOperation operation : expected.keySet()) {
            TriggerHandler.resetLoopCounts();
            RecordingHandler handler = handlerFor(operation);
            handler.run();
            Assert.areEqual(expected.get(operation), handler.lastEvent, 'Wrong method for ' + operation);
        }
    }

    @IsTest
    static void throwsWhenCalledOutsideATrigger() {
        RecordingHandler handler = new RecordingHandler();
        try {
            handler.run();
            Assert.fail('Expected a TriggerHandlerException');
        } catch (TriggerHandler.TriggerHandlerException e) {
            Assert.isTrue(e.getMessage().contains('outside of a trigger'), e.getMessage());
        }
    }

    @IsTest
    static void bypassedHandlerDoesNotRun() {
        RecordingHandler handler = handlerFor(System.TriggerOperation.BEFORE_INSERT);
        String name = ((TriggerHandler) handler).getHandlerName();

        TriggerHandler.bypass(name);
        Assert.isTrue(TriggerHandler.isBypassed(name), 'Handler should be marked as bypassed');
        handler.run();
        Assert.isNull(handler.lastEvent, 'A bypassed handler should not run');

        TriggerHandler.clearBypass(name);
        handler.run();
        Assert.areEqual('beforeInsert', handler.lastEvent, 'Handler should run again after clearBypass');
    }

    @IsTest
    static void clearAllBypassesRemovesEveryBypass() {
        TriggerHandler.bypass('HandlerOne');
        TriggerHandler.bypass('HandlerTwo');

        TriggerHandler.clearAllBypasses();

        Assert.isFalse(TriggerHandler.isBypassed('HandlerOne'), 'HandlerOne bypass should be cleared');
        Assert.isFalse(TriggerHandler.isBypassed('HandlerTwo'), 'HandlerTwo bypass should be cleared');
    }

    @IsTest
    static void inactiveHandlerDoesNotRun() {
        RecordingHandler handler = handlerFor(System.TriggerOperation.AFTER_UPDATE);
        TriggerHandler.activeOverrides.put(((TriggerHandler) handler).getHandlerName(), false);

        handler.run();

        Assert.isNull(handler.lastEvent, 'A handler switched off in settings should not run');
    }

    @IsTest
    static void handlerWithoutSettingRecordIsActive() {
        Assert.isTrue(TriggerHandler.isActive('HandlerWithNoSettingRecord'), 'Handlers without a setting record should run');
    }

    @IsTest
    static void stopsRunawayRecursion() {
        RecordingHandler handler = handlerFor(System.TriggerOperation.AFTER_UPDATE);
        handler.setMaxLoopCount(2);

        handler.run();
        handler.run();
        try {
            handler.run();
            Assert.fail('Expected the loop guard to stop the third run');
        } catch (TriggerHandler.TriggerHandlerException e) {
            Assert.isTrue(e.getMessage().contains('Maximum loop count'), e.getMessage());
        }
    }

    @IsTest
    static void differentEventsDoNotShareTheLoopCount() {
        RecordingHandler insertHandler = handlerFor(System.TriggerOperation.AFTER_INSERT);
        RecordingHandler updateHandler = handlerFor(System.TriggerOperation.AFTER_UPDATE);
        insertHandler.setMaxLoopCount(1);
        updateHandler.setMaxLoopCount(1);

        insertHandler.run();
        updateHandler.run();

        Assert.areEqual('afterUpdate', updateHandler.lastEvent, 'An update after an insert is not recursion');
    }

    @IsTest
    static void handlerNameIsTheClassName() {
        Assert.areEqual('AccountTriggerHandler', ((TriggerHandler) new AccountTriggerHandler()).getHandlerName(), 'Name should match the class');
    }
}

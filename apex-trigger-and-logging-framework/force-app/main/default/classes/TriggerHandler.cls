/**
 * Base class for all trigger handlers.
 *
 * One trigger per object calls `new XyzTriggerHandler().run();` and the handler
 * overrides only the events it needs. The base class adds:
 *  - routing to the right method for the current trigger event
 *  - bypassing a handler from code (e.g. during data loads or in tests)
 *  - switching a handler off without a deployment (Trigger_Setting__mdt)
 *  - a recursion guard that stops runaway trigger loops (counted per handler
 *    and per trigger event, so a normal insert-then-update never trips it)
 */
@SuppressWarnings('PMD.EmptyStatementBlock') // empty virtual methods are meant to be overridden
public virtual class TriggerHandler {

    private static final Integer DEFAULT_MAX_LOOP_COUNT = 5;
    private static final Pattern VALID_DEVELOPER_NAME = Pattern.compile('^[A-Za-z][A-Za-z0-9_]{0,39}$');

    private static Set<String> bypassedHandlers = new Set<String>();
    private static Map<String, Integer> loopCountByHandler = new Map<String, Integer>();

    /** Lets tests switch a handler on or off without custom metadata records. */
    @TestVisible
    private static Map<String, Boolean> activeOverrides = new Map<String, Boolean>();

    @TestVisible
    private System.TriggerOperation context;
    @TestVisible
    private Boolean isTriggerExecuting;
    private Integer maxLoopCount = DEFAULT_MAX_LOOP_COUNT;

    public TriggerHandler() {
        this.isTriggerExecuting = Trigger.isExecuting;
        this.context = Trigger.operationType;
    }

    /** Entry point called from the trigger. */
    public void run() {
        if (!this.isTriggerExecuting || this.context == null) {
            throw new TriggerHandlerException('Trigger handler called outside of a trigger execution.');
        }

        String handlerName = getHandlerName();
        if (isBypassed(handlerName) || !isActive(handlerName)) {
            return;
        }
        checkLoopCount(handlerName + ':' + this.context.name());

        switch on this.context {
            when BEFORE_INSERT { this.beforeInsert(); }
            when BEFORE_UPDATE { this.beforeUpdate(); }
            when BEFORE_DELETE { this.beforeDelete(); }
            when AFTER_INSERT { this.afterInsert(); }
            when AFTER_UPDATE { this.afterUpdate(); }
            when AFTER_DELETE { this.afterDelete(); }
            when AFTER_UNDELETE { this.afterUndelete(); }
        }
    }

    /** Changes how many times this handler may run in one transaction. */
    public void setMaxLoopCount(Integer maxCount) {
        this.maxLoopCount = maxCount;
    }

    // ---------------------------------------------------------------------
    // Bypass API
    // ---------------------------------------------------------------------

    public static void bypass(String handlerName) {
        bypassedHandlers.add(handlerName);
    }

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    public static Boolean isBypassed(String handlerName) {
        return bypassedHandlers.contains(handlerName);
    }

    public static void clearAllBypasses() {
        bypassedHandlers.clear();
    }

    // ---------------------------------------------------------------------
    // Events for subclasses to override
    // ---------------------------------------------------------------------

    protected virtual void beforeInsert() {}
    protected virtual void beforeUpdate() {}
    protected virtual void beforeDelete() {}
    protected virtual void afterInsert() {}
    protected virtual void afterUpdate() {}
    protected virtual void afterDelete() {}
    protected virtual void afterUndelete() {}

    // ---------------------------------------------------------------------
    // Internals
    // ---------------------------------------------------------------------

    @TestVisible
    private String getHandlerName() {
        String description = String.valueOf(this);
        Integer colon = description.indexOf(':');
        return colon > 0 ? description.substring(0, colon) : description;
    }

    @TestVisible
    private static Boolean isActive(String handlerName) {
        if (activeOverrides.containsKey(handlerName)) {
            return activeOverrides.get(handlerName);
        }
        // Inner classes (e.g. in tests) can't have a matching DeveloperName.
        if (!VALID_DEVELOPER_NAME.matcher(handlerName).matches()) {
            return true;
        }
        Trigger_Setting__mdt setting = Trigger_Setting__mdt.getInstance(handlerName);
        return setting == null || setting.Is_Active__c;
    }

    private void checkLoopCount(String loopKey) {
        Integer count = loopCountByHandler.containsKey(loopKey)
            ? loopCountByHandler.get(loopKey) + 1
            : 1;
        loopCountByHandler.put(loopKey, count);
        if (count > this.maxLoopCount) {
            throw new TriggerHandlerException(
                'Maximum loop count of ' + this.maxLoopCount + ' reached in ' + loopKey + '.'
            );
        }
    }

    /** Lets tests simulate a trigger event without DML. */
    @TestVisible
    private void setTriggerContext(System.TriggerOperation operation) {
        this.context = operation;
        this.isTriggerExecuting = operation != null;
    }

    @TestVisible
    private static void resetLoopCounts() {
        loopCountByHandler.clear();
    }

    public class TriggerHandlerException extends Exception {}
}

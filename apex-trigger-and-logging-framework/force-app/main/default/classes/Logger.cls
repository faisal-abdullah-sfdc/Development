/**
 * Central logger for Apex.
 *
 * Log entries are buffered in memory and published as Log_Event__e platform
 * events when flush() is called. Because the events publish immediately, the
 * logs are saved even if the transaction that wrote them is rolled back,
 * which is exactly when you need them most.
 *
 * Usage:
 *   try {
 *       ...
 *   } catch (Exception e) {
 *       Logger.error('MyClass.myMethod', e, recordId);
 *   } finally {
 *       Logger.flush();
 *   }
 */
@SuppressWarnings('PMD.AvoidDebugStatements') // last-resort output when a log event cannot be published
public without sharing class Logger {

    public enum Level { ERROR, WARN, INFO, DEBUG }

    @TestVisible
    private static final Integer MESSAGE_MAX_LENGTH = 131072;
    @TestVisible
    private static final Integer STACK_TRACE_MAX_LENGTH = 32768;
    private static final Integer SOURCE_MAX_LENGTH = 255;

    private static List<Log_Event__e> buffer = new List<Log_Event__e>();
    private static String transactionId;

    // ---------------------------------------------------------------------
    // Public API
    // ---------------------------------------------------------------------

    public static void error(String source, Exception ex) {
        error(source, ex, null);
    }

    public static void error(String source, Exception ex, Id recordId) {
        Log_Event__e event = build(Level.ERROR, source, ex.getMessage(), recordId);
        event.Exception_Type__c = ex.getTypeName();
        event.Stack_Trace__c = truncate(ex.getStackTraceString(), STACK_TRACE_MAX_LENGTH);
        buffer.add(event);
    }

    public static void error(String source, String message, Id recordId) {
        buffer.add(build(Level.ERROR, source, message, recordId));
    }

    public static void warn(String source, String message) {
        warn(source, message, null);
    }

    public static void warn(String source, String message, Id recordId) {
        buffer.add(build(Level.WARN, source, message, recordId));
    }

    public static void info(String source, String message) {
        buffer.add(build(Level.INFO, source, message, null));
    }

    public static void debug(String source, String message) {
        buffer.add(build(Level.DEBUG, source, message, null));
    }

    /** Publishes all buffered entries. Safe to call when the buffer is empty. */
    public static void flush() {
        if (buffer.isEmpty()) {
            return;
        }
        List<Database.SaveResult> results = EventBus.publish(buffer);
        for (Database.SaveResult result : results) {
            if (!result.isSuccess()) {
                for (Database.Error err : result.getErrors()) {
                    System.debug(LoggingLevel.ERROR, 'Logger could not publish a log event: ' + err.getMessage());
                }
            }
        }
        buffer.clear();
    }

    /** Number of entries waiting to be published. */
    public static Integer pendingCount() {
        return buffer.size();
    }

    // ---------------------------------------------------------------------
    // Internals
    // ---------------------------------------------------------------------

    @SuppressWarnings('PMD.ExcessiveParameterList')
    private static Log_Event__e build(Level level, String source, String message, Id recordId) {
        return new Log_Event__e(
            Level__c = level.name(),
            Source__c = truncate(source, SOURCE_MAX_LENGTH),
            Message__c = truncate(message, MESSAGE_MAX_LENGTH),
            Record_Id__c = recordId == null ? null : String.valueOf(recordId),
            Transaction_Id__c = getTransactionId(),
            Logged_By_Id__c = UserInfo.getUserId(),
            Logged_At__c = Datetime.now()
        );
    }

    @TestVisible
    private static String getTransactionId() {
        if (transactionId == null) {
            transactionId = Request.getCurrent().getRequestId();
        }
        return transactionId;
    }

    @TestVisible
    private static String truncate(String value, Integer maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.left(maxLength);
    }
}

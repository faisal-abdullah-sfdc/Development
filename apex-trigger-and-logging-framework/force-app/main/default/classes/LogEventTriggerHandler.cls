/**
 * Turns published Log_Event__e platform events into Log__c records.
 *
 * Platform event triggers run as the Automated Process user, so the original
 * user is carried on the event (Logged_By_Id__c) and copied to the log.
 */
@SuppressWarnings('PMD.AvoidDebugStatements') // logging failures cannot be logged through Logger without looping
public without sharing class LogEventTriggerHandler extends TriggerHandler {

    private final List<Log_Event__e> events;

    public LogEventTriggerHandler() {
        this((List<Log_Event__e>) Trigger.new);
    }

    @TestVisible
    private LogEventTriggerHandler(List<Log_Event__e> events) {
        this.events = events == null ? new List<Log_Event__e>() : events;
    }

    protected override void afterInsert() {
        List<Log__c> logs = new List<Log__c>();
        for (Log_Event__e event : this.events) {
            logs.add(toLog(event));
        }

        List<Database.SaveResult> results = Database.insert(logs, false);
        for (Database.SaveResult result : results) {
            if (!result.isSuccess()) {
                // Never call Logger here: that would publish more events and could loop.
                System.debug(LoggingLevel.ERROR, 'Could not save log: ' + result.getErrors());
            }
        }
    }

    @TestVisible
    private static Log__c toLog(Log_Event__e event) {
        return new Log__c(
            Level__c = event.Level__c,
            Source__c = event.Source__c,
            Message__c = event.Message__c,
            Stack_Trace__c = event.Stack_Trace__c,
            Exception_Type__c = event.Exception_Type__c,
            Record_Id__c = event.Record_Id__c,
            Transaction_Id__c = event.Transaction_Id__c,
            Logged_At__c = event.Logged_At__c,
            Logged_By__c = toUserId(event.Logged_By_Id__c)
        );
    }

    @TestVisible
    private static Id toUserId(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            Id candidate = Id.valueOf(value);
            return candidate.getSobjectType() == User.SObjectType ? candidate : null;
        } catch (StringException e) {
            return null;
        }
    }
}

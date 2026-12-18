/**
 * Saves published Log_Event__e platform events as Log__c records.
 */
trigger LogEventTrigger on Log_Event__e (after insert) {
    new LogEventTriggerHandler().run();
}

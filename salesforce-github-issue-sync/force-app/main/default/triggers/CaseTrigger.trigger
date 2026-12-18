/**
 * One trigger per object: all logic lives in CaseTriggerHandler.
 */
trigger CaseTrigger on Case (
    before insert, before update, before delete,
    after insert, after update, after delete, after undelete
) {
    new CaseTriggerHandler().run();
}

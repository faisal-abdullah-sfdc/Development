/**
 * After a Case is created, queues a job that opens a matching GitHub issue.
 * Built on the TriggerHandler framework from apex-trigger-and-logging-framework.
 */
public with sharing class CaseTriggerHandler extends TriggerHandler {

    private final List<Case> newCases;

    public CaseTriggerHandler() {
        this.newCases = (List<Case>) Trigger.new;
    }

    protected override void afterInsert() {
        if (GitHubIssueService.getSettings() == null) {
            return;
        }

        Set<Id> caseIds = new Set<Id>();
        for (Case c : this.newCases) {
            if (String.isBlank(c.Issue_Id__c)) {
                caseIds.add(c.Id);
            }
        }
        if (caseIds.isEmpty()) {
            return;
        }

        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new GitHubIssueQueueable(caseIds));
        } else {
            Logger.warn('CaseTriggerHandler.afterInsert', 'Queueable limit reached; GitHub issues not created for ' + caseIds.size() + ' cases.');
            Logger.flush();
        }
    }
}

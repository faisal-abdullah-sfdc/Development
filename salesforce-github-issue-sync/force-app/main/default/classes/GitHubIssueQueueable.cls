/**
 * Creates one GitHub issue per Case and writes the issue's number, link and
 * status back to the Case.
 *
 * Runs asynchronously because Apex triggers can't make callouts. Each run
 * handles up to BATCH_SIZE Cases (callout limit is 100 per transaction) and
 * chains another run for the rest.
 */
// Every failure is caught and logged per Case, so a Finalizer would add nothing.
@SuppressWarnings('PMD.QueueableWithoutFinalizer')
public with sharing class GitHubIssueQueueable implements Queueable, Database.AllowsCallouts {

    @TestVisible
    private static final Integer BATCH_SIZE = 50;
    private static final String SOURCE = 'GitHubIssueQueueable.execute';

    private final List<Id> caseIds;

    public GitHubIssueQueueable(Set<Id> caseIds) {
        this.caseIds = new List<Id>(caseIds);
    }

    public void execute(QueueableContext context) {
        List<Id> currentBatch = new List<Id>();
        Set<Id> remaining = new Set<Id>();
        for (Id caseId : this.caseIds) {
            if (currentBatch.size() < BATCH_SIZE) {
                currentBatch.add(caseId);
            } else {
                remaining.add(caseId);
            }
        }

        saveIssueLinks(createIssues(currentBatch));
        Logger.flush();

        if (!remaining.isEmpty() && !Test.isRunningTest()) {
            System.enqueueJob(new GitHubIssueQueueable(remaining));
        }
    }

    /** Calls GitHub once per unlinked Case. All callouts happen before any DML. */
    private static List<Case> createIssues(List<Id> caseIds) {
        List<Case> updates = new List<Case>();
        for (Case c : [
            SELECT Id, CaseNumber, Subject, Description, Priority, Origin
            FROM Case
            WHERE Id IN :caseIds AND Issue_Id__c = null
            WITH SYSTEM_MODE
        ]) {
            try {
                GitHubIssueService.Issue issue = GitHubIssueService.createIssue(titleFor(c), bodyFor(c));
                updates.add(new Case(
                    Id = c.Id,
                    Issue_Id__c = String.valueOf(issue.issueNumber),
                    Issue_url__c = issue.url,
                    Issue_Status__c = 'Open'
                ));
            } catch (Exception e) {
                Logger.error(SOURCE, e, c.Id);
            }
        }
        return updates;
    }

    private static void saveIssueLinks(List<Case> updates) {
        if (updates.isEmpty()) {
            return;
        }
        List<Database.SaveResult> results = Database.update(updates, false);
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                Logger.error(SOURCE, 'Issue created but Case not updated: ' + results[i].getErrors()[0].getMessage(), updates[i].Id);
            }
        }
    }

    @TestVisible
    private static String titleFor(Case c) {
        String subject = String.isBlank(c.Subject) ? '(no subject)' : c.Subject;
        return ('[Case ' + c.CaseNumber + '] ' + subject).left(250);
    }

    @TestVisible
    private static String bodyFor(Case c) {
        String caseUrl = URL.getOrgDomainUrl().toExternalForm() + '/' + c.Id;
        List<String> lines = new List<String>{
            '**Salesforce Case:** [' + c.CaseNumber + '](' + caseUrl + ')',
            '**Priority:** ' + (c.Priority == null ? '-' : c.Priority),
            '**Origin:** ' + (c.Origin == null ? '-' : c.Origin),
            '',
            String.isBlank(c.Description) ? '_No description._' : c.Description,
            '',
            '---',
            '_Created automatically from Salesforce. Closing this issue marks the Case\'s Issue Status as Closed._'
        };
        return String.join(lines, '\n').left(60000);
    }
}

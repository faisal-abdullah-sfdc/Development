/**
 * REST endpoint called by GitHub Actions when an issue is closed or reopened.
 *
 * POST /services/apexrest/github/issue-status
 * Body: { "issueNumber": 12, "state": "closed" }
 *
 * Every Case linked to that issue gets its Issue Status set to Closed (or back
 * to Open when the issue is reopened).
 */
@RestResource(urlMapping='/github/issue-status')
global with sharing class CaseIssueStatusResource {

    global class Result {
        global Integer issueNumber;
        global String issueStatus;
        global Integer casesUpdated;
        global String error;
    }

    @HttpPost
    global static Result updateStatus(Integer issueNumber, String state) {
        Result result = new Result();
        result.issueNumber = issueNumber;
        result.casesUpdated = 0;

        String status = toCaseStatus(state);
        if (issueNumber == null || issueNumber <= 0 || status == null) {
            result.error = 'Send a positive issueNumber and a state of "closed" or "open".';
            setStatusCode(400);
            return result;
        }
        result.issueStatus = status;

        String issueId = String.valueOf(issueNumber);
        List<Case> cases = [
            SELECT Id, Issue_Status__c
            FROM Case
            WHERE Issue_Id__c = :issueId
            WITH USER_MODE
        ];
        List<Case> updates = new List<Case>();
        for (Case c : cases) {
            if (c.Issue_Status__c != status) {
                updates.add(new Case(Id = c.Id, Issue_Status__c = status));
            }
        }
        if (!updates.isEmpty()) {
            update as user updates;
        }
        result.casesUpdated = updates.size();
        return result;
    }

    @TestVisible
    private static String toCaseStatus(String githubState) {
        if (githubState == null) {
            return null;
        }
        switch on githubState.toLowerCase() {
            when 'closed' { return 'Closed'; }
            when 'open', 'reopened' { return 'Open'; }
            when else { return null; }
        }
    }

    private static void setStatusCode(Integer code) {
        if (RestContext.response != null) {
            RestContext.response.statusCode = code;
        }
    }
}

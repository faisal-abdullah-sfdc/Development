@IsTest
private class GitHubIssueSyncTest {

    private static List<Case> newCases(Integer count) {
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < count; i++) {
            cases.add(new Case(Subject = 'Login page error ' + i, Description = 'Steps to reproduce ' + i, Origin = 'Web'));
        }
        return cases;
    }

    // ---------------------------------------------------------------------
    // Salesforce -> GitHub
    // ---------------------------------------------------------------------

    @IsTest
    static void newCaseCreatesIssueAndFillsIssueFields() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(true);
        GitHubApiMock mock = new GitHubApiMock(201, 12);
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        insert newCases(1);
        Test.stopTest(); // runs the queueable

        Case c = [SELECT Issue_Id__c, Issue_url__c, Issue_Status__c FROM Case LIMIT 1];
        Assert.areEqual('12', c.Issue_Id__c, 'Issue number should be stored');
        Assert.areEqual('https://github.com/test-owner/test-repo/issues/12', c.Issue_url__c, 'Issue link should be stored');
        Assert.areEqual('Open', c.Issue_Status__c, 'New issue should be Open');

        HttpRequest request = mock.requests[0];
        Assert.areEqual('POST', request.getMethod(), 'Issue should be created with POST');
        Assert.areEqual('callout:GitHub_API/repos/test-owner/test-repo/issues', request.getEndpoint(), 'Wrong endpoint');
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.getBody());
        Assert.isTrue(((String) body.get('title')).contains('Login page error 0'), 'Title should include the Case subject');
        Assert.areEqual(new List<Object>{ 'salesforce-case' }, body.get('labels'), 'Configured label should be added');
    }

    @IsTest
    static void eachCaseInABulkInsertGetsItsOwnIssue() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(true);
        Test.setMock(HttpCalloutMock.class, new GitHubApiMock(201, 100));

        Test.startTest();
        insert newCases(GitHubIssueQueueable.BATCH_SIZE);
        Test.stopTest();

        Assert.areEqual(GitHubIssueQueueable.BATCH_SIZE, [SELECT COUNT() FROM Case WHERE Issue_Status__c = 'Open'], 'Every Case should be linked');
        Assert.areEqual(GitHubIssueQueueable.BATCH_SIZE, [SELECT COUNT_DISTINCT(Issue_Id__c) n FROM Case][0].get('n'), 'Issue numbers should be unique');
    }

    @IsTest
    static void githubErrorIsLoggedAndCaseIsLeftUnlinked() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(true);
        Test.setMock(HttpCalloutMock.class, new GitHubApiMock(401, 1));

        Test.startTest();
        insert newCases(1);
        Test.stopTest();
        Test.getEventBus().deliver(); // save the error log published by the queueable

        Case c = [SELECT Id, Issue_Id__c, Issue_Status__c FROM Case LIMIT 1];
        Assert.isNull(c.Issue_Id__c, 'Case should not be linked when GitHub fails');
        Assert.isNull(c.Issue_Status__c, 'Issue Status should stay empty when GitHub fails');

        Log__c log = [SELECT Level__c, Source__c, Message__c, Record_Id__c FROM Log__c LIMIT 1];
        Assert.areEqual('ERROR', log.Level__c, 'Failure should be logged as an error');
        Assert.areEqual(String.valueOf(c.Id), log.Record_Id__c, 'Log should point at the Case');
        Assert.isTrue(log.Message__c.contains('401'), 'Log should include the GitHub status code');
    }

    @IsTest
    static void noIssueWhenSyncIsSwitchedOff() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(false);
        GitHubApiMock mock = new GitHubApiMock(201, 1);
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        insert newCases(1);
        Test.stopTest();

        Assert.areEqual(0, mock.requests.size(), 'No callout should be made when the sync is off');
        Assert.isNull([SELECT Issue_Id__c FROM Case LIMIT 1].Issue_Id__c, 'Case should stay unlinked');
    }

    @IsTest
    static void caseThatAlreadyHasAnIssueIsSkipped() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(true);
        GitHubApiMock mock = new GitHubApiMock(201, 1);
        Test.setMock(HttpCalloutMock.class, mock);

        Case linked = newCases(1)[0];
        linked.Issue_Id__c = '7';

        Test.startTest();
        insert linked;
        Test.stopTest();

        Assert.areEqual(0, mock.requests.size(), 'An already linked Case should not create another issue');
    }

    @IsTest
    static void serviceRejectsCallsWhenNotConfigured() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(false);
        try {
            GitHubIssueService.createIssue('Title', 'Body');
            Assert.fail('Expected a GitHubException');
        } catch (GitHubIssueService.GitHubException e) {
            Assert.isTrue(e.getMessage().contains('switched off'), e.getMessage());
        }
    }

    @IsTest
    static void issueBodyLinksBackToTheCase() {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(false);
        Case c = new Case(Subject = null, Description = null);
        insert c;
        c = [SELECT Id, CaseNumber, Subject, Description, Priority, Origin FROM Case WHERE Id = :c.Id];

        Assert.isTrue(GitHubIssueQueueable.titleFor(c).contains('(no subject)'), 'Blank subject should get a placeholder');
        String body = GitHubIssueQueueable.bodyFor(c);
        Assert.isTrue(body.contains(c.Id), 'Body should link to the Case');
        Assert.isTrue(body.contains('_No description._'), 'Blank description should get a placeholder');
    }

    // ---------------------------------------------------------------------
    // GitHub -> Salesforce
    // ---------------------------------------------------------------------

    private static void insertLinkedCases(String issueId, Integer count) {
        GitHubIssueService.settingsOverride = GitHubApiMock.testSettings(false);
        List<Case> cases = newCases(count);
        for (Case c : cases) {
            c.Issue_Id__c = issueId;
            c.Issue_Status__c = 'Open';
        }
        insert cases;
    }

    @IsTest
    static void closingAnIssueClosesEveryLinkedCase() {
        insertLinkedCases('42', 3);
        insertLinkedCases('43', 1);

        Test.startTest();
        CaseIssueStatusResource.Result result = CaseIssueStatusResource.updateStatus(42, 'closed');
        Test.stopTest();

        Assert.areEqual(3, result.casesUpdated, 'All three Cases linked to #42 should be updated');
        Assert.areEqual('Closed', result.issueStatus, 'Status should be Closed');
        Assert.areEqual(3, [SELECT COUNT() FROM Case WHERE Issue_Id__c = '42' AND Issue_Status__c = 'Closed'], 'Linked Cases should be Closed');
        Assert.areEqual('Open', [SELECT Issue_Status__c FROM Case WHERE Issue_Id__c = '43'].Issue_Status__c, 'Other issues are untouched');
    }

    @IsTest
    static void reopeningAnIssueReopensLinkedCases() {
        insertLinkedCases('42', 2);
        CaseIssueStatusResource.updateStatus(42, 'closed');

        CaseIssueStatusResource.Result result = CaseIssueStatusResource.updateStatus(42, 'open');

        Assert.areEqual(2, result.casesUpdated, 'Both Cases should be reopened');
        Assert.areEqual(2, [SELECT COUNT() FROM Case WHERE Issue_Status__c = 'Open'], 'Cases should be Open again');
    }

    @IsTest
    static void unknownIssueUpdatesNothing() {
        insertLinkedCases('42', 1);

        CaseIssueStatusResource.Result result = CaseIssueStatusResource.updateStatus(999, 'closed');

        Assert.areEqual(0, result.casesUpdated, 'No Case is linked to #999');
        Assert.isNull(result.error, 'An unknown issue is not an error');
    }

    @IsTest
    static void invalidRequestIsRejected() {
        RestContext.response = new RestResponse();

        CaseIssueStatusResource.Result result = CaseIssueStatusResource.updateStatus(null, 'closed');
        Assert.areEqual(400, RestContext.response.statusCode, 'Missing issue number should return 400');
        Assert.isNotNull(result.error, 'An error message should be returned');

        result = CaseIssueStatusResource.updateStatus(5, 'deleted');
        Assert.isNotNull(result.error, 'Unknown state should be rejected');
    }

    @IsTest
    static void githubStatesMapToCaseStatuses() {
        Assert.areEqual('Closed', CaseIssueStatusResource.toCaseStatus('closed'), 'closed maps to Closed');
        Assert.areEqual('Open', CaseIssueStatusResource.toCaseStatus('OPEN'), 'open maps to Open');
        Assert.areEqual('Open', CaseIssueStatusResource.toCaseStatus('reopened'), 'reopened maps to Open');
        Assert.isNull(CaseIssueStatusResource.toCaseStatus(null), 'null maps to null');
    }

    @IsTest
    static void parsesGitHubIssueJson() {
        GitHubIssueService.Issue issue = GitHubIssueService.parseIssue(
            '{"number": 5, "html_url": "https://github.com/a/b/issues/5", "state": "open", "id": 123456}'
        );
        Assert.areEqual(5, issue.issueNumber, 'number should be read');
        Assert.areEqual('https://github.com/a/b/issues/5', issue.url, 'html_url should be read');
        Assert.areEqual('open', issue.state, 'state should be read');
    }
}

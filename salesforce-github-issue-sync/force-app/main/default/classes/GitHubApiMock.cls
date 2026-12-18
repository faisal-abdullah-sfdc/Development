/**
 * Fake GitHub API for tests. Returns a created issue, or an error status.
 */
@IsTest
public class GitHubApiMock implements HttpCalloutMock {

    private final Integer statusCode;
    private Integer nextIssueNumber;
    public List<HttpRequest> requests = new List<HttpRequest>();

    public GitHubApiMock(Integer statusCode, Integer firstIssueNumber) {
        this.statusCode = statusCode;
        this.nextIssueNumber = firstIssueNumber;
    }

    public HttpResponse respond(HttpRequest request) {
        this.requests.add(request);
        HttpResponse response = new HttpResponse();
        response.setHeader('Content-Type', 'application/json');
        response.setStatusCode(this.statusCode);
        if (this.statusCode == 201) {
            Integer issueNumber = this.nextIssueNumber++;
            response.setBody(JSON.serialize(new Map<String, Object>{
                'number' => issueNumber,
                'html_url' => 'https://github.com/test-owner/test-repo/issues/' + issueNumber,
                'state' => 'open'
            }));
        } else {
            response.setBody('{"message":"Bad credentials"}');
        }
        return response;
    }

    /** Settings used by every test, so tests never depend on the deployed record. */
    public static GitHub_Sync_Setting__mdt testSettings(Boolean isActive) {
        // Custom metadata fields can't be assigned directly, so build the record from JSON.
        return (GitHub_Sync_Setting__mdt) JSON.deserialize(
            JSON.serialize(new Map<String, Object>{
                'DeveloperName' => 'Default',
                'Owner__c' => 'test-owner',
                'Repository__c' => 'test-repo',
                'Issue_Label__c' => 'salesforce-case',
                'Is_Active__c' => isActive
            }),
            GitHub_Sync_Setting__mdt.class
        );
    }
}

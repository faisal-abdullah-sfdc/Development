/**
 * Talks to the GitHub REST API through the GitHub_API named credential.
 * The access token lives in the GitHub external credential, never in code.
 */
public with sharing class GitHubIssueService {

    @TestVisible
    private static final String NAMED_CREDENTIAL = 'callout:GitHub_API';
    private static final String API_VERSION = '2022-11-28';
    private static final Integer TIMEOUT_MS = 20000;

    /** Lets tests supply settings without relying on the deployed record. */
    @TestVisible
    private static GitHub_Sync_Setting__mdt settingsOverride;

    /** The parts of a GitHub issue that are copied to the Case. */
    public class Issue {
        public Integer issueNumber;
        public String url;
        public String state;
    }

    public class GitHubException extends Exception {}

    /** Returns the active settings, or null when the sync is switched off or not configured. */
    public static GitHub_Sync_Setting__mdt getSettings() {
        GitHub_Sync_Setting__mdt settings = settingsOverride != null
            ? settingsOverride
            : GitHub_Sync_Setting__mdt.getInstance('Default');
        if (settings == null || !settings.Is_Active__c
                || String.isBlank(settings.Owner__c) || String.isBlank(settings.Repository__c)) {
            return null;
        }
        return settings;
    }

    /** Creates an issue in the configured repository and returns its number, link and state. */
    public static Issue createIssue(String title, String body) {
        GitHub_Sync_Setting__mdt settings = getSettings();
        if (settings == null) {
            throw new GitHubException('GitHub sync is switched off or the Default setting is missing.');
        }

        Map<String, Object> payload = new Map<String, Object>{
            'title' => title,
            'body' => body
        };
        if (String.isNotBlank(settings.Issue_Label__c)) {
            payload.put('labels', new List<String>{ settings.Issue_Label__c });
        }

        HttpRequest request = new HttpRequest();
        request.setEndpoint(
            NAMED_CREDENTIAL + '/repos/'
            + EncodingUtil.urlEncode(settings.Owner__c, 'UTF-8') + '/'
            + EncodingUtil.urlEncode(settings.Repository__c, 'UTF-8') + '/issues'
        );
        request.setMethod('POST');
        request.setHeader('Accept', 'application/vnd.github+json');
        request.setHeader('X-GitHub-Api-Version', API_VERSION);
        request.setHeader('Content-Type', 'application/json');
        request.setTimeout(TIMEOUT_MS);
        request.setBody(JSON.serialize(payload));

        HttpResponse response = new Http().send(request);
        if (response.getStatusCode() != 201) {
            throw new GitHubException(
                'GitHub returned ' + response.getStatusCode() + ': ' + String.valueOf(response.getBody()).left(500)
            );
        }
        return parseIssue(response.getBody());
    }

    @TestVisible
    private static Issue parseIssue(String json) {
        Map<String, Object> raw = (Map<String, Object>) System.JSON.deserializeUntyped(json);
        Issue issue = new Issue();
        issue.issueNumber = (Integer) raw.get('number');
        issue.url = (String) raw.get('html_url');
        issue.state = (String) raw.get('state');
        return issue;
    }
}

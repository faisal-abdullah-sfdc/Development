# Salesforce Case ↔ GitHub Issue Sync

Keeps support and engineering in step without copy-and-paste:

1. **A Case is created in Salesforce** → a GitHub issue is opened automatically, and the Case gets the issue's **Issue Id**, **Issue url** and **Issue Status = Open**.
2. **The issue is closed on GitHub** → every Case linked to that issue gets **Issue Status = Closed**. Reopening the issue sets them back to **Open**.

No middleware and no public endpoint in Salesforce: Salesforce calls GitHub through a Named Credential, and GitHub calls Salesforce from a GitHub Actions workflow.

![How it works](docs/architecture.png)

## See it working

**1. A new Case gets its GitHub issue fields automatically**
![Case record with Issue Id, Issue url and Issue Status](docs/case-record.png)

**2. The issue Salesforce created on GitHub, with a link back to the Case**
![GitHub issue created from the Case](docs/github-issue.png)

**3. Closing the issue runs the GitHub Action, which updates the linked Case**
![GitHub Actions run: Issue #1 closed, Cases updated: 1](docs/actions-run.png)

**4. The Named Credential: the token lives in Salesforce, not in code**
![GitHub API named credential](docs/named-credential.png)

---

## What's inside

| Component | Type | Purpose |
|---|---|---|
| `CaseTrigger` / `CaseTriggerHandler` | Trigger + class | After a Case is created, queues issue creation (built on the [trigger framework](../apex-trigger-and-logging-framework)) |
| `GitHubIssueQueueable` | Queueable Apex | Creates one issue per Case (50 per run, chains for more) and writes the issue fields back |
| `GitHubIssueService` | Apex class | GitHub REST API client (`POST /repos/{owner}/{repo}/issues`) |
| `CaseIssueStatusResource` | Apex REST | `POST /services/apexrest/github/issue-status` updates every Case linked to an issue |
| `GitHub_API` / `GitHub` | Named + External Credential | GitHub base URL and token. **The token is entered in Setup, never stored in code** |
| `GitHub_Sync_Setting__mdt` | Custom metadata | Owner, repository, label and an on/off switch |
| `GitHub_Issue_Sync` | Permission set | Access to the credential, the Case fields and the REST endpoint |
| `Issue_Id__c`, `Issue_url__c`, `Issue_Status__c` | Case fields | Issue number, link, and Open / Closed |
| [`.github/workflows/github-issue-to-salesforce.yml`](../.github/workflows/github-issue-to-salesforce.yml) | GitHub Action | Runs on `issues: closed / reopened` and calls the REST endpoint |
| `GitHubIssueSyncTest`, `GitHubApiMock` | Tests | 13 tests with a mocked GitHub API, both directions, success and failure paths |

**Error handling:** if GitHub rejects a request (bad token, repo not found, rate limit), the Case is left unlinked and the error is saved as a **Log** record with the Case Id, using the Logger from the framework project.

---

## Setup

**Requires** [apex-trigger-and-logging-framework](../apex-trigger-and-logging-framework) to be deployed first (`TriggerHandler`, `Logger`).

### 1. Deploy to Salesforce
```bash
cd salesforce-github-issue-sync
sf project deploy start --source-dir force-app --target-org demo-org --test-level RunSpecifiedTests --tests GitHubIssueSyncTest
sf org assign permset --name GitHub_Issue_Sync --target-org demo-org
```
Assign **GitHub Issue Sync** to every user who creates Cases. The callout runs as them.

### 2. Create a GitHub token
GitHub → Settings → Developer settings → **Fine-grained tokens** → Generate new token:
- Repository access: **Only select repositories** → the repository in `GitHub_Sync_Setting.Default`
- Permissions: **Issues: Read and write**

### 3. Put the token in Salesforce
Setup → **Named Credentials** → **External Credentials** → **GitHub** → Principals → **GitHub_Token** → Authentication Parameters → **Add**:
- Name: `Token`
- Value: the GitHub token

### 4. Let GitHub update Salesforce
1. Get the org's auth URL: `sf org display --verbose --target-org demo-org` and copy the **Sfdx Auth Url** value.
2. GitHub repo → Settings → Secrets and variables → Actions → **New repository secret**: name `SFDX_AUTH_URL`, value the auth URL.

### 5. Choose the repository (optional)
Setup → Custom Metadata Types → **GitHub Sync Setting** → **Default**: change Owner, Repository or Label, or uncheck **Is Active** to pause the sync.

---

## Try it
1. Create a Case with a Subject and Description. Within a few seconds the Case shows **Issue Id**, a clickable **Issue url** and **Issue Status = Open**.
2. Open the issue on GitHub: title `[Case 00001026] <Subject>`, with a link back to the Case and the `salesforce-case` label.
3. Close the issue. The **GitHub issue status to Salesforce Cases** action runs, and the Case shows **Issue Status = Closed**.

Test the REST endpoint on its own:
```bash
sf api request rest /services/apexrest/github/issue-status --method POST \
  --body '{"issueNumber": 12, "state": "closed"}' --target-org demo-org
```

## Design notes
- **Issue Id stores the issue number** (e.g. `12` for #12): it's what people see in GitHub and in the issue link, and it's what the closed event carries.
- **Callouts in a Queueable:** triggers can't call external services, so the trigger queues the work. All callouts finish before any DML, as Salesforce requires.
- **Many Cases, one issue:** the close step updates *every* Case with that Issue Id, so you can link duplicate Cases to one issue by hand.
- **Least privilege:** the token only needs Issues access to one repository, and the REST endpoint runs in user mode, so the integration user's permissions apply.

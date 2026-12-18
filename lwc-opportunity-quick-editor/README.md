# Opportunity Quick Editor (LWC)

Sales reps keep their pipeline up to date one record at a time: open the Opportunity, edit, save, go back, repeat. Pipeline reviews end up with stale stages and close dates.

This Lightning Web Component sits on the **Account page** and lists the account's **open Opportunities** in one table. Reps edit **Stage, Amount, Close Date and Next Step** inline and save every row with one click.

![How it works](docs/architecture.png)

## See it working

**1. Open deals on the Account page, with the pipeline total and overdue close dates flagged**
![Open Opportunities table with pipeline total](docs/quick-editor-table.png)

**2. Stage is edited with a real dropdown (custom datatable column type)**
![Stage picklist dropdown inline in the table](docs/stage-dropdown.png)

**3. A row that fails validation keeps its edits and shows the error, while the others save**
![Row error: Required fields are missing: Close Date](docs/row-error.png)

**4. Saved rows refresh in place**
![Toast: 2 opportunities saved](docs/saved-toast.png)

## Features

- **Inline editing**, with a real dropdown for Stage. `lightning-datatable` can't edit picklists out of the box, so the project adds a small custom `picklist` column type.
- **One save for all rows**, with a partial save: if one row fails validation, the others still save, and the failed row keeps its edits with the error shown on the cell.
- **Pipeline summary**: the total open amount and how many deals are past their close date. Overdue close dates are highlighted.
- **Respects permissions**: Apex runs in user mode (sharing, object and field security), and a column is only editable if the user can edit that field.
- **Safe by design**: the server only accepts Stage, Amount, Close Date and Next Step. Any other field sent from the browser is ignored.
- The rest of the record page refreshes after a save.

## What's inside

| Component | Type | Purpose |
|---|---|---|
| `opportunityQuickEditor` | LWC | The card: table, summary, save and error handling |
| `quickEditDatatable` | LWC | `lightning-datatable` extended with an editable `picklist` column type |
| `OpportunityQuickEditController` | Apex class | Reads open Opportunities and saves edits (user mode, `allOrNone = false`, per-row results) |
| `Opportunity_Quick_Editor` | Permission set | Access to the Apex class. The user's own Opportunity permissions still apply |
| `OpportunityQuickEditControllerTest` | Apex tests | 8 tests: sorting, closed deals excluded, save, partial failure, ignored fields, limits |
| `__tests__/opportunityQuickEditor.test.js` | Jest tests | 11 tests: rendering, overdue rows, field permissions, save, row errors, cancel |

## Setup

This project is standalone and has no dependency on the other projects in this repo.

### 1. Deploy
```bash
cd lwc-opportunity-quick-editor
sf project deploy start --source-dir force-app --target-org demo-org --test-level RunSpecifiedTests --tests OpportunityQuickEditControllerTest
sf org assign permset --name Opportunity_Quick_Editor --target-org demo-org
```

### 2. Add it to the Account page
Open any Account → ⚙️ → **Edit Page** → drag **Opportunity Quick Editor** (under Custom components) onto the page → **Save** → **Activate** if prompted.

### 3. Run the Jest tests (optional)
```bash
npm install
npm test
```

## Continuous integration

[`.github/workflows/lwc-opportunity-quick-editor.yml`](../.github/workflows/lwc-opportunity-quick-editor.yml) runs the Jest tests and PMD static analysis on every push.

---

Built by **Faisal Abdullah**, Salesforce Developer. [Upwork](https://www.upwork.com/freelancers/~019a02e695548fd79f)

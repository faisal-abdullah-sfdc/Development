# Apex Trigger & Logging Framework

A small, production-style Salesforce framework that I use as a starting point on client orgs:

- **One trigger per object.** All logic lives in handler classes that extend a shared `TriggerHandler` base.
- **Switch handlers off without a deployment** using the `Trigger_Setting__mdt` custom metadata type, or bypass them from code during data loads.
- **Recursion guard** that stops runaway trigger loops before they hit governor limits. It counts each handler and trigger event separately, so normal insert-then-update flows never trip it.
- **Central `Logger`** that saves errors, warnings and info messages as `Log__c` records, **even when the transaction rolls back**, by publishing them as platform events.

Everything is built from scratch in a Developer Edition org with sample data. No client code or data is included.

![How it works](docs/architecture.png)

## See it working

**1. A new Account with 2,000,000 revenue: Rating set to Hot and an onboarding task created automatically**
![Account with Rating Hot and an onboarding call task](docs/account-rating-and-task.png)

**2. Deleting an Account that still has an open Opportunity is blocked**
![Delete blocked: This account has open opportunities](docs/blocked-delete.png)

---

## What's inside

| Component | Type | Purpose |
|---|---|---|
| `TriggerHandler` | Apex class | Base class: routes trigger events, bypass API, on/off switch, loop guard |
| `AccountTriggerHandler` | Apex class | Example handler on Account (see below) |
| `AccountTrigger` | Apex trigger | The only trigger on Account. It just calls the handler |
| `Logger` | Apex class | `error`, `warn`, `info`, `debug` and `flush()` |
| `Log_Event__e` | Platform event | Carries log entries out of the transaction (Publish Immediately) |
| `LogEventTrigger` / `LogEventTriggerHandler` | Trigger + class | Saves each event as a `Log__c` record |
| `Log__c` | Custom object | Stored logs, with **All** and **Errors** list views and a **Logs** tab |
| `Trigger_Setting__mdt` | Custom metadata | One record per handler. Uncheck **Is Active** to switch it off |
| `Log_Viewer` | Permission set | Read and clean up logs |
| `*Test`, `TestDataFactory` | Test classes | Tests for every class, including a 200-record bulk test |

### The example: `AccountTriggerHandler`
| Event | What it does |
|---|---|
| Before insert / update | Sets **Rating** from **Annual Revenue**: Hot (≥ 1M), Warm (≥ 100K), Cold |
| Before delete | Blocks deleting an account that still has open opportunities |
| After insert | Creates an onboarding task for the account owner and logs any task that fails |

---

## Usage

### Add a handler for another object
```apex
trigger ContactTrigger on Contact (before insert, before update, after insert, after update) {
    new ContactTriggerHandler().run();
}
```
```apex
public with sharing class ContactTriggerHandler extends TriggerHandler {
    protected override void beforeInsert() {
        for (Contact c : (List<Contact>) Trigger.new) {
            // your logic
        }
    }
}
```

### Bypass a handler during a data load or in a test
```apex
TriggerHandler.bypass('AccountTriggerHandler');
insert accounts;
TriggerHandler.clearBypass('AccountTriggerHandler');
```

### Switch a handler off in production without deploying
Setup → Custom Metadata Types → **Trigger Setting** → Manage Records → open the handler's record → uncheck **Is Active**.
Handlers with no record run by default.

### Log from any Apex
```apex
try {
    // ...
} catch (Exception e) {
    Logger.error('InvoiceService.post', e, invoice.Id);
} finally {
    Logger.flush(); // publishes everything buffered in this transaction
}
```
Then open the **Logs** tab and use the **Errors** list view.

---

## Deploy to your own org

You need [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) and a Developer Edition org ([sign up free](https://developer.salesforce.com/signup)).

```bash
git clone https://github.com/faisal-abdullah-sfdc/Development.git
cd Development/apex-trigger-and-logging-framework

sf org login web --alias demo-org
sf project deploy start --source-dir force-app --target-org demo-org --test-level RunLocalTests
sf org assign permset --name Log_Viewer --target-org demo-org
sf org open --target-org demo-org
```

Run the tests on their own:
```bash
sf apex run test --target-org demo-org --test-level RunLocalTests --code-coverage --result-format human --wait 10
```

### Try it
1. Create an Account with Annual Revenue 2,000,000. The **Rating** is set to **Hot** and an onboarding task appears.
2. Add an open Opportunity to it, then try deleting the Account. The delete is blocked.
3. Run this in **Developer Console → Execute Anonymous**, then open the **Logs** tab:
   ```apex
   Logger.info('Demo', 'Hello from the logger');
   try { Integer zero = 0; Integer x = 1 / zero; } catch (Exception e) { Logger.error('Demo', e); }
   Logger.flush();
   ```

---

## Design notes
- **Why platform events for logging?** A normal `insert` of a log record is undone when the transaction fails, which is exactly when you need the log. `Log_Event__e` uses **Publish Immediately**, so the event survives a rollback and a separate trigger saves it.
- **Who wrote the log?** Platform event triggers run as the Automated Process user, so the original user's Id travels on the event and is copied to **Logged By**.
- **System mode on purpose:** the delete check reads opportunities in system mode, so the rule can't be skipped by a user who can't see every opportunity.
- **Static analysis:** the code passes [PMD](https://pmd.github.io/) with the rules in [`config/pmd-ruleset.xml`](config/pmd-ruleset.xml), which also run on every push.

## About me
I'm Faisal, a Salesforce Developer and Integration Specialist (Platform Developer I, Platform App Builder).
[Hire me on Upwork](https://www.upwork.com/freelancers/~019a02e695548fd79f) · [Trailblazer profile](https://www.salesforce.com/trailblazer/faisal-abdullah)

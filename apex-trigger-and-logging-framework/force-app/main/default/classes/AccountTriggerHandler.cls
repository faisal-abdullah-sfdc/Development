/**
 * Example handler showing the framework on a standard object.
 *
 *  - before insert / update: sets Rating from Annual Revenue
 *  - before delete: blocks deleting accounts that still have open opportunities
 *  - after insert: creates an onboarding task for the account owner, logging any failures
 */
public with sharing class AccountTriggerHandler extends TriggerHandler {

    @TestVisible
    private static final Decimal HOT_REVENUE = 1000000;
    @TestVisible
    private static final Decimal WARM_REVENUE = 100000;

    private final List<Account> newAccounts;
    private final Map<Id, Account> oldAccountsById;

    public AccountTriggerHandler() {
        this.newAccounts = (List<Account>) Trigger.new;
        this.oldAccountsById = (Map<Id, Account>) Trigger.oldMap;
    }

    protected override void beforeInsert() {
        for (Account acc : this.newAccounts) {
            acc.Rating = ratingFor(acc.AnnualRevenue);
        }
    }

    protected override void beforeUpdate() {
        for (Account acc : this.newAccounts) {
            Account oldAcc = this.oldAccountsById.get(acc.Id);
            if (acc.AnnualRevenue != oldAcc.AnnualRevenue) {
                acc.Rating = ratingFor(acc.AnnualRevenue);
            }
        }
    }

    protected override void beforeDelete() {
        // System mode on purpose: the rule must see every open opportunity,
        // including ones the current user cannot see.
        Set<Id> accountIds = this.oldAccountsById.keySet();
        Set<Id> accountsWithOpenDeals = new Set<Id>();
        for (AggregateResult row : [
            SELECT AccountId
            FROM Opportunity
            WHERE AccountId IN :accountIds AND IsClosed = false
            WITH SYSTEM_MODE
            GROUP BY AccountId
        ]) {
            accountsWithOpenDeals.add((Id) row.get('AccountId'));
        }

        for (Id accountId : accountsWithOpenDeals) {
            this.oldAccountsById.get(accountId)
                .addError('This account has open opportunities. Close or move them before deleting the account.');
        }
    }

    protected override void afterInsert() {
        List<Task> tasks = new List<Task>();
        for (Account acc : this.newAccounts) {
            tasks.add(new Task(
                Subject = 'Onboarding call: ' + acc.Name,
                WhatId = acc.Id,
                OwnerId = acc.OwnerId,
                ActivityDate = Date.today().addDays(3),
                Priority = 'Normal',
                Status = 'Not Started'
            ));
        }

        try {
            List<Database.SaveResult> results = Database.insert(tasks, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    Logger.warn(
                        'AccountTriggerHandler.afterInsert',
                        'Onboarding task not created: ' + results[i].getErrors()[0].getMessage(),
                        this.newAccounts[i].Id
                    );
                }
            }
        } catch (Exception e) {
            Logger.error('AccountTriggerHandler.afterInsert', e);
        } finally {
            Logger.flush();
        }
    }

    @TestVisible
    private static String ratingFor(Decimal annualRevenue) {
        if (annualRevenue == null) {
            return null;
        }
        if (annualRevenue >= HOT_REVENUE) {
            return 'Hot';
        }
        if (annualRevenue >= WARM_REVENUE) {
            return 'Warm';
        }
        return 'Cold';
    }
}

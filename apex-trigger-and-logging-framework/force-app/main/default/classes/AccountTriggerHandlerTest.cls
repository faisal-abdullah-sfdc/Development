@IsTest
private class AccountTriggerHandlerTest {

    @IsTest
    static void ratingIsSetOnInsertFromAnnualRevenue() {
        List<Account> accounts = new List<Account>{
            new Account(Name = 'Hot', AnnualRevenue = 2000000),
            new Account(Name = 'Warm', AnnualRevenue = 250000),
            new Account(Name = 'Cold', AnnualRevenue = 5000),
            new Account(Name = 'Unknown')
        };

        Test.startTest();
        insert accounts;
        Test.stopTest();

        Map<String, String> ratingByName = new Map<String, String>();
        for (Account acc : [SELECT Name, Rating FROM Account]) {
            ratingByName.put(acc.Name, acc.Rating);
        }
        Assert.areEqual('Hot', ratingByName.get('Hot'), 'Unexpected value for ratingByName.get(\'Hot\')');
        Assert.areEqual('Warm', ratingByName.get('Warm'), 'Unexpected value for ratingByName.get(\'Warm\')');
        Assert.areEqual('Cold', ratingByName.get('Cold'), 'Unexpected value for ratingByName.get(\'Cold\')');
        Assert.isNull(ratingByName.get('Unknown'), 'Expected null: ratingByName.get(\'Unknown\')');
    }

    @IsTest
    static void ratingIsUpdatedWhenRevenueChanges() {
        Account acc = TestDataFactory.createAccounts(1, 5000, true)[0];

        Test.startTest();
        acc.AnnualRevenue = 1500000;
        update acc;
        Test.stopTest();

        Assert.areEqual('Hot', [SELECT Rating FROM Account WHERE Id = :acc.Id].Rating, 'Unexpected value for [SELECT Rating FROM Account WHERE Id = :acc.Id].Rating');
    }

    @IsTest
    static void ratingIsKeptWhenRevenueDoesNotChange() {
        Account acc = TestDataFactory.createAccounts(1, 5000, true)[0];
        acc.Rating = 'Warm';

        Test.startTest();
        update acc;
        Test.stopTest();

        Assert.areEqual('Warm', [SELECT Rating FROM Account WHERE Id = :acc.Id].Rating, 'Manual rating should be kept');
    }

    @IsTest
    static void cannotDeleteAccountWithOpenOpportunity() {
        Account acc = TestDataFactory.createAccounts(1, null, true)[0];
        TestDataFactory.createOpportunity(acc.Id, 'Prospecting', true);

        Test.startTest();
        Database.DeleteResult result = Database.delete(acc, false);
        Test.stopTest();

        Assert.isFalse(result.isSuccess(), 'Delete should be blocked');
        Assert.isTrue(result.getErrors()[0].getMessage().contains('open opportunities'), 'Expected true: result.getErrors()[0].getMessage().contains(\'open opportunities\')');
    }

    @IsTest
    static void canDeleteAccountWithOnlyClosedOpportunities() {
        // Closed Lost on purpose: Salesforce itself can refuse to delete accounts
        // that have Closed Won opportunities, which would hide what this test checks.
        Account acc = TestDataFactory.createAccounts(1, null, true)[0];
        TestDataFactory.createOpportunity(acc.Id, 'Closed Lost', true);

        Test.startTest();
        Database.DeleteResult result = Database.delete(acc, false);
        Test.stopTest();

        Assert.isTrue(result.isSuccess(), 'Delete should be allowed, but got: ' + result.getErrors());
    }

    @IsTest
    static void onboardingTaskIsCreatedForEachAccount() {
        Test.startTest();
        List<Account> accounts = TestDataFactory.createAccounts(200, 50000, true);
        Test.stopTest();

        Assert.areEqual(200, [SELECT COUNT() FROM Task WHERE WhatId IN :accounts AND Subject LIKE 'Onboarding call:%'], 'Unexpected value for [SELECT COUNT() FROM Task WHERE WhatId IN :accounts AND Subject LI...');
    }

    @IsTest
    static void bypassSkipsHandlerLogic() {
        TriggerHandler.bypass('AccountTriggerHandler');

        Test.startTest();
        Account acc = TestDataFactory.createAccounts(1, 2000000, true)[0];
        Test.stopTest();

        Assert.isNull([SELECT Rating FROM Account WHERE Id = :acc.Id].Rating, 'Bypassed handler should not set Rating');
        Assert.areEqual(0, [SELECT COUNT() FROM Task WHERE WhatId = :acc.Id], 'Unexpected value for [SELECT COUNT() FROM Task WHERE WhatId = :acc.Id]');
    }

    @IsTest
    static void ratingForHandlesBoundaries() {
        Assert.areEqual('Hot', AccountTriggerHandler.ratingFor(AccountTriggerHandler.HOT_REVENUE), 'Unexpected value for AccountTriggerHandler.ratingFor(AccountTriggerHandler.HOT_REVENUE)');
        Assert.areEqual('Warm', AccountTriggerHandler.ratingFor(AccountTriggerHandler.WARM_REVENUE), 'Unexpected value for AccountTriggerHandler.ratingFor(AccountTriggerHandler.WARM_REVENUE)');
        Assert.areEqual('Cold', AccountTriggerHandler.ratingFor(AccountTriggerHandler.WARM_REVENUE - 1), 'Unexpected value for AccountTriggerHandler.ratingFor(AccountTriggerHandler.WARM_REVENUE...');
        Assert.isNull(AccountTriggerHandler.ratingFor(null), 'Expected null: AccountTriggerHandler.ratingFor(null)');
    }
}

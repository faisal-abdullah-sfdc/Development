@IsTest
private class OpportunityQuickEditControllerTest {

    @TestSetup
    static void setup() {
        Account account = new Account(Name = 'Quick Edit Test Account');
        insert account;

        Date today = Date.today();
        insert new List<Opportunity>{
            new Opportunity(Name = 'Open Later', AccountId = account.Id, StageName = 'Prospecting', CloseDate = today.addDays(30), Amount = 1000),
            new Opportunity(Name = 'Open Sooner', AccountId = account.Id, StageName = 'Qualification', CloseDate = today.addDays(5), Amount = 2000),
            new Opportunity(Name = 'Already Won', AccountId = account.Id, StageName = 'Closed Won', CloseDate = today, Amount = 5000)
        };
    }

    private static Id accountId() {
        return [SELECT Id FROM Account WHERE Name = 'Quick Edit Test Account' LIMIT 1].Id;
    }

    private static Opportunity opp(String name) {
        return [SELECT Id, Name, StageName, Amount, CloseDate, NextStep, Description FROM Opportunity WHERE Name = :name LIMIT 1];
    }

    @IsTest
    static void returnsOnlyOpenOpportunitiesSortedByCloseDate() {
        Test.startTest();
        List<Opportunity> result = OpportunityQuickEditController.getOpenOpportunities(accountId());
        Test.stopTest();

        Assert.areEqual(2, result.size(), 'Closed opportunities should be left out');
        Assert.areEqual('Open Sooner', result[0].Name, 'The earliest close date should come first');
        Assert.areEqual('Open Later', result[1].Name, 'The later close date should come second');
    }

    @IsTest
    static void returnsEmptyListWhenAccountIdIsNull() {
        Assert.areEqual(0, OpportunityQuickEditController.getOpenOpportunities(null).size(), 'A null Account Id should return no rows');
    }

    @IsTest
    static void savesEditedRows() {
        Opportunity sooner = opp('Open Sooner');
        Date newDate = Date.today().addDays(60);

        Test.startTest();
        List<OpportunityQuickEditController.RowResult> results = OpportunityQuickEditController.saveOpportunities(
            new List<Opportunity>{
                new Opportunity(Id = sooner.Id, StageName = 'Negotiation/Review', Amount = 7500, CloseDate = newDate, NextStep = 'Send contract')
            }
        );
        Test.stopTest();

        Assert.areEqual(1, results.size(), 'One result per row');
        Assert.isTrue(results[0].success, 'The row should save: ' + results[0].messages);

        Opportunity saved = opp('Open Sooner');
        Assert.areEqual('Negotiation/Review', saved.StageName, 'Stage should be updated');
        Assert.areEqual(7500, saved.Amount, 'Amount should be updated');
        Assert.areEqual(newDate, saved.CloseDate, 'Close Date should be updated');
        Assert.areEqual('Send contract', saved.NextStep, 'Next Step should be updated');
    }

    @IsTest
    static void oneBadRowDoesNotBlockTheOthers() {
        Opportunity sooner = opp('Open Sooner');
        Opportunity later = opp('Open Later');

        Opportunity badRow = new Opportunity(Id = later.Id);
        badRow.CloseDate = null; // Close Date is required, so this row must fail

        Test.startTest();
        List<OpportunityQuickEditController.RowResult> results = OpportunityQuickEditController.saveOpportunities(
            new List<Opportunity>{ new Opportunity(Id = sooner.Id, NextStep = 'Call on Monday'), badRow }
        );
        Test.stopTest();

        Assert.isTrue(results[0].success, 'The good row should save');
        Assert.isFalse(results[1].success, 'The row without a Close Date should fail');
        Assert.areEqual(later.Id, results[1].recordId, 'The failed result should point at its row');
        Assert.isFalse(results[1].messages.isEmpty(), 'The failed row should carry an error message');

        Assert.areEqual('Call on Monday', opp('Open Sooner').NextStep, 'The good row should be saved');
        Assert.areEqual(later.CloseDate, opp('Open Later').CloseDate, 'The bad row should be unchanged');
    }

    @IsTest
    static void ignoresFieldsThatAreNotEditableHere() {
        Opportunity sooner = opp('Open Sooner');

        Test.startTest();
        OpportunityQuickEditController.saveOpportunities(
            new List<Opportunity>{ new Opportunity(Id = sooner.Id, NextStep = 'Demo', Description = 'Should not be saved', Name = 'Renamed') }
        );
        Test.stopTest();

        Opportunity saved = opp('Open Sooner');
        Assert.areEqual('Demo', saved.NextStep, 'Allowed field should be saved');
        Assert.isNull(saved.Description, 'Description is not editable here and must be ignored');
        Assert.areEqual('Open Sooner', saved.Name, 'Name is not editable here and must be ignored');
    }

    @IsTest
    static void emptyInputReturnsNoResults() {
        Assert.areEqual(0, OpportunityQuickEditController.saveOpportunities(null).size(), 'Null input should return no results');
        Assert.areEqual(0, OpportunityQuickEditController.saveOpportunities(new List<Opportunity>()).size(), 'Empty input should return no results');
    }

    @IsTest
    static void rejectsRowsWithoutAnId() {
        try {
            OpportunityQuickEditController.saveOpportunities(new List<Opportunity>{ new Opportunity(NextStep = 'No Id') });
            Assert.fail('A row without an Id should be rejected');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Opportunity Id'), 'Unexpected message: ' + e.getMessage());
        }
    }

    @IsTest
    static void rejectsTooManyRows() {
        Id someId = opp('Open Sooner').Id;
        List<Opportunity> tooMany = new List<Opportunity>();
        for (Integer i = 0; i <= OpportunityQuickEditController.MAX_ROWS; i++) {
            tooMany.add(new Opportunity(Id = someId));
        }
        try {
            OpportunityQuickEditController.saveOpportunities(tooMany);
            Assert.fail('More than the row limit should be rejected');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains(String.valueOf(OpportunityQuickEditController.MAX_ROWS)), 'Unexpected message: ' + e.getMessage());
        }
    }
}

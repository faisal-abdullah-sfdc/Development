/**
 * Builds test records in one place so tests stay short and consistent.
 */
@IsTest
public class TestDataFactory {

    public static List<Account> createAccounts(Integer count, Decimal annualRevenue, Boolean doInsert) {
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            accounts.add(new Account(Name = 'Test Account ' + i, AnnualRevenue = annualRevenue));
        }
        if (doInsert) {
            insert accounts;
        }
        return accounts;
    }

    public static Opportunity createOpportunity(Id accountId, String stageName, Boolean doInsert) {
        Opportunity opp = new Opportunity(
            Name = 'Test Opportunity',
            AccountId = accountId,
            StageName = stageName,
            CloseDate = Date.today().addDays(30)
        );
        if (doInsert) {
            insert opp;
        }
        return opp;
    }
}

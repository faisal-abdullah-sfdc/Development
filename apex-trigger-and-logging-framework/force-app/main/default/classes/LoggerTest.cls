@IsTest
private class LoggerTest {

    @IsTest
    static void errorWithExceptionIsSavedAsLog() {
        Account acc = TestDataFactory.createAccounts(1, null, true)[0];

        Test.startTest();
        try {
            Integer zero = 0;
            Integer result = 1 / zero;
            Assert.fail('Expected a MathException but got ' + result);
        } catch (MathException e) {
            Logger.error('LoggerTest.errorWithExceptionIsSavedAsLog', e, acc.Id);
        }
        Logger.flush();
        Test.stopTest(); // delivers the platform events

        Log__c log = [
            SELECT Level__c, Source__c, Message__c, Exception_Type__c, Stack_Trace__c,
                   Record_Id__c, Transaction_Id__c, Logged_By__c, Logged_At__c
            FROM Log__c
            WHERE Level__c = 'ERROR'
            LIMIT 1
        ];
        Assert.areEqual('LoggerTest.errorWithExceptionIsSavedAsLog', log.Source__c, 'Unexpected value for log.Source__c');
        Assert.areEqual('System.MathException', log.Exception_Type__c, 'Unexpected value for log.Exception_Type__c');
        Assert.areEqual(String.valueOf(acc.Id), log.Record_Id__c, 'Unexpected value for log.Record_Id__c');
        Assert.areEqual(UserInfo.getUserId(), log.Logged_By__c, 'Unexpected value for log.Logged_By__c');
        Assert.isNotNull(log.Stack_Trace__c, 'Expected a value for log.Stack_Trace__c');
        Assert.isNotNull(log.Transaction_Id__c, 'Expected a value for log.Transaction_Id__c');
        Assert.isNotNull(log.Logged_At__c, 'Expected a value for log.Logged_At__c');
    }

    @IsTest
    static void allLevelsAreSaved() {
        Test.startTest();
        Logger.error('Source', 'error message', null);
        Logger.warn('Source', 'warn message');
        Logger.info('Source', 'info message');
        Logger.debug('Source', 'debug message');
        Assert.areEqual(4, Logger.pendingCount(), 'Unexpected value for Logger.pendingCount()');
        Logger.flush();
        Assert.areEqual(0, Logger.pendingCount(), 'Buffer should be empty after flush');
        Test.stopTest();

        Set<String> levels = new Set<String>();
        for (Log__c log : [SELECT Level__c FROM Log__c]) {
            levels.add(log.Level__c);
        }
        Assert.areEqual(new Set<String>{ 'ERROR', 'WARN', 'INFO', 'DEBUG' }, levels, 'Unexpected value for levels');
    }

    @IsTest
    static void logsSurviveARolledBackTransaction() {
        Test.startTest();
        Savepoint sp = Database.setSavepoint();
        insert new Account(Name = 'Rolled back');
        Logger.info('LoggerTest', 'written before rollback');
        Logger.flush();
        Database.rollback(sp);
        Test.stopTest();

        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE Name = 'Rolled back'], 'Account should be rolled back');
        Assert.areEqual(1, [SELECT COUNT() FROM Log__c WHERE Level__c = 'INFO'], 'Log should survive the rollback');
    }

    @IsTest
    static void flushWithEmptyBufferDoesNothing() {
        Test.startTest();
        Logger.flush();
        Test.stopTest();

        Assert.areEqual(0, [SELECT COUNT() FROM Log__c], 'Unexpected value for [SELECT COUNT() FROM Log__c]');
    }

    @IsTest
    static void longMessagesAreTruncated() {
        String longText = 'x'.repeat(Logger.MESSAGE_MAX_LENGTH + 10);
        Assert.areEqual(Logger.MESSAGE_MAX_LENGTH, Logger.truncate(longText, Logger.MESSAGE_MAX_LENGTH).length(), 'Unexpected value for Logger.truncate(longText, Logger.MESSAGE_MAX_LENGTH).length()');
        Assert.isNull(Logger.truncate(null, 10), 'Expected null: Logger.truncate(null, 10)');
        Assert.areEqual('short', Logger.truncate('short', 10), 'Unexpected value for Logger.truncate(\'short\', 10)');
    }

    @IsTest
    static void transactionIdIsStableWithinATransaction() {
        Assert.areEqual(Logger.getTransactionId(), Logger.getTransactionId(), 'Unexpected value for Logger.getTransactionId()');
    }

    @IsTest
    static void invalidUserIdsAreIgnored() {
        Assert.isNull(LogEventTriggerHandler.toUserId(null), 'Expected null: LogEventTriggerHandler.toUserId(null)');
        Assert.isNull(LogEventTriggerHandler.toUserId('not-an-id'), 'Expected null: LogEventTriggerHandler.toUserId(\'not-an-id\')');
        Account acc = TestDataFactory.createAccounts(1, null, true)[0];
        Assert.isNull(LogEventTriggerHandler.toUserId(acc.Id), 'Non-user Ids should be ignored');
        Assert.areEqual(UserInfo.getUserId(), LogEventTriggerHandler.toUserId(UserInfo.getUserId()), 'Unexpected value for LogEventTriggerHandler.toUserId(UserInfo.getUserId())');
    }
}

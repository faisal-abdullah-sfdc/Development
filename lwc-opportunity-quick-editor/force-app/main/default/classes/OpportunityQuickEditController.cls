/**
 * Backs the opportunityQuickEditor LWC: lists an Account's open Opportunities
 * and saves inline edits in one call.
 *
 * - Runs in user mode, so sharing, object and field permissions are enforced.
 * - Only Stage, Amount, Close Date and Next Step can be changed; any other
 *   field sent from the browser is ignored.
 * - Saves with allOrNone = false: one bad row does not block the others,
 *   and each row's result is returned so the table can show its error.
 */
public with sharing class OpportunityQuickEditController {

    @TestVisible
    private static final Integer MAX_ROWS = 200;

    @TestVisible
    private static final Set<String> EDITABLE_FIELDS = new Set<String>{
        'StageName', 'Amount', 'CloseDate', 'NextStep'
    };

    /** Result of saving one row, returned to the component. */
    public class RowResult {
        @AuraEnabled public Id recordId;
        @AuraEnabled public Boolean success;
        @AuraEnabled public List<String> messages;
        @AuraEnabled public List<String> fieldNames;

        RowResult(Id recordId) {
            this.recordId = recordId;
            this.success = true;
            this.messages = new List<String>();
            this.fieldNames = new List<String>();
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpenOpportunities(Id accountId) {
        if (accountId == null) {
            return new List<Opportunity>();
        }
        try {
            return [
                SELECT Id, Name, StageName, Amount, CloseDate, NextStep
                FROM Opportunity
                WHERE AccountId = :accountId AND IsClosed = false
                WITH USER_MODE
                ORDER BY CloseDate ASC, Name ASC
                LIMIT :MAX_ROWS
            ];
        } catch (QueryException e) {
            throw newAuraException('You do not have access to these Opportunity fields: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static List<RowResult> saveOpportunities(List<Opportunity> records) {
        if (records == null || records.isEmpty()) {
            return new List<RowResult>();
        }
        if (records.size() > MAX_ROWS) {
            throw newAuraException('You can save at most ' + MAX_ROWS + ' rows at a time.');
        }

        List<Opportunity> toUpdate = new List<Opportunity>();
        for (Opportunity draft : records) {
            toUpdate.add(copyEditableFields(draft));
        }

        List<Database.SaveResult> saveResults = Database.update(toUpdate, false, AccessLevel.USER_MODE);

        List<RowResult> results = new List<RowResult>();
        for (Integer i = 0; i < saveResults.size(); i++) {
            results.add(toRowResult(toUpdate[i].Id, saveResults[i]));
        }
        return results;
    }

    /** Builds a clean record holding only the Id and the fields users may edit here. */
    @TestVisible
    private static Opportunity copyEditableFields(Opportunity draft) {
        if (draft == null || draft.Id == null) {
            throw newAuraException('Every row must include the Opportunity Id.');
        }
        Opportunity clean = new Opportunity(Id = draft.Id);
        Map<String, Object> populated = draft.getPopulatedFieldsAsMap();
        for (String fieldName : EDITABLE_FIELDS) {
            if (populated.containsKey(fieldName)) {
                clean.put(fieldName, populated.get(fieldName));
            }
        }
        return clean;
    }

    private static RowResult toRowResult(Id recordId, Database.SaveResult saveResult) {
        RowResult result = new RowResult(recordId);
        if (saveResult.isSuccess()) {
            return result;
        }
        result.success = false;
        for (Database.Error error : saveResult.getErrors()) {
            result.messages.add(error.getMessage());
            result.fieldNames.addAll(error.getFields());
        }
        return result;
    }

    private static AuraHandledException newAuraException(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}

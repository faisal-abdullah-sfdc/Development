import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { getObjectInfo, getPicklistValues } from 'lightning/uiObjectInfoApi';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import OPPORTUNITY_OBJECT from '@salesforce/schema/Opportunity';
import STAGE_FIELD from '@salesforce/schema/Opportunity.StageName';
import getOpenOpportunities from '@salesforce/apex/OpportunityQuickEditController.getOpenOpportunities';
import saveOpportunities from '@salesforce/apex/OpportunityQuickEditController.saveOpportunities';

/** Fields the table lets users edit (the Apex controller enforces the same list). */
export const EDITABLE_FIELDS = ['StageName', 'Amount', 'CloseDate', 'NextStep'];

/**
 * Lists the open Opportunities of the Account it sits on and lets users
 * edit Stage, Amount, Close Date and Next Step inline, then save all rows at once.
 * Rows that fail validation keep their edits and show the error on the row.
 */
export default class OpportunityQuickEditor extends LightningElement {
    @api recordId;

    records = [];
    draftValues = [];
    errors;
    errorMessage;
    isSaving = false;
    stageOptions = [];
    defaultRecordTypeId;
    // Nothing is editable until we know the user's field permissions.
    updateableFields = new Set();
    wiredResult;

    @wire(getObjectInfo, { objectApiName: OPPORTUNITY_OBJECT })
    wiredObjectInfo({ data }) {
        if (data) {
            this.defaultRecordTypeId = data.defaultRecordTypeId;
            this.updateableFields = new Set(EDITABLE_FIELDS.filter((field) => data.fields[field]?.updateable));
        }
    }

    @wire(getPicklistValues, { recordTypeId: '$defaultRecordTypeId', fieldApiName: STAGE_FIELD })
    wiredStages({ data }) {
        if (data) {
            this.stageOptions = data.values.map(({ label, value }) => ({ label, value }));
        }
    }

    @wire(getOpenOpportunities, { accountId: '$recordId' })
    wiredOpportunities(result) {
        this.wiredResult = result;
        if (result.data) {
            this.records = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.records = [];
            this.errorMessage = reduceError(result.error);
        }
    }

    get isLoaded() {
        return Boolean(this.wiredResult && (this.wiredResult.data || this.wiredResult.error));
    }

    get isLoading() {
        return !this.isLoaded || this.isSaving;
    }

    get hasRows() {
        return this.records.length > 0;
    }

    get cardTitle() {
        return this.isLoaded ? `Open Opportunities (${this.records.length})` : 'Open Opportunities';
    }

    get totalAmount() {
        return this.records.reduce((sum, record) => sum + (record.Amount || 0), 0);
    }

    get overdueCount() {
        const today = todayIso();
        return this.records.filter((record) => record.CloseDate && record.CloseDate < today).length;
    }

    get overdueLabel() {
        const count = this.overdueCount;
        return `${count} past close date`;
    }

    get rows() {
        const today = todayIso();
        return this.records.map((record) => {
            const overdue = Boolean(record.CloseDate && record.CloseDate < today);
            return {
                ...record,
                nameUrl: `/${record.Id}`,
                closeDateClass: overdue ? 'slds-text-color_error' : '',
                closeDateIcon: overdue ? 'utility:warning' : ''
            };
        });
    }

    get columns() {
        const canEdit = (field) => this.updateableFields.has(field);
        return [
            {
                label: 'Opportunity',
                fieldName: 'nameUrl',
                type: 'url',
                typeAttributes: { label: { fieldName: 'Name' }, target: '_self' },
                wrapText: true
            },
            {
                label: 'Stage',
                fieldName: 'StageName',
                type: 'picklist',
                editable: canEdit('StageName'),
                typeAttributes: { options: this.stageOptions },
                wrapText: true
            },
            {
                label: 'Amount',
                fieldName: 'Amount',
                type: 'currency',
                editable: canEdit('Amount'),
                cellAttributes: { alignment: 'left' }
            },
            {
                label: 'Close Date',
                fieldName: 'CloseDate',
                type: 'date-local',
                editable: canEdit('CloseDate'),
                typeAttributes: { day: 'numeric', month: 'short', year: 'numeric' },
                cellAttributes: {
                    class: { fieldName: 'closeDateClass' },
                    iconName: { fieldName: 'closeDateIcon' },
                    iconPosition: 'right',
                    iconAlternativeText: 'Past close date'
                }
            },
            {
                label: 'Next Step',
                fieldName: 'NextStep',
                type: 'text',
                editable: canEdit('NextStep'),
                wrapText: true
            }
        ];
    }

    async handleSave(event) {
        const drafts = event.detail.draftValues;
        this.isSaving = true;
        try {
            const results = await saveOpportunities({ records: drafts.map(toApexRecord) });
            const failed = results.filter((result) => !result.success);
            const savedIds = results.filter((result) => result.success).map((result) => result.recordId);
            const failedIds = new Set(failed.map((result) => result.recordId));

            // Keep the edits of rows that failed so the user can fix them.
            this.draftValues = drafts.filter((draft) => failedIds.has(draft.Id));
            this.errors = buildTableErrors(failed, this.records);

            if (savedIds.length) {
                await notifyRecordUpdateAvailable(savedIds.map((recordId) => ({ recordId })));
                await refreshApex(this.wiredResult);
                this.toast('success', `${savedIds.length} ${savedIds.length === 1 ? 'opportunity' : 'opportunities'} saved`);
            }
            if (failed.length) {
                this.toast('error', `${failed.length} ${failed.length === 1 ? 'row was' : 'rows were'} not saved`, 'Fix the highlighted rows and save again.');
            }
        } catch (error) {
            this.toast('error', 'Could not save changes', reduceError(error));
        } finally {
            this.isSaving = false;
        }
    }

    handleCancel() {
        this.draftValues = [];
        this.errors = undefined;
    }

    handleRefresh() {
        return refreshApex(this.wiredResult);
    }

    toast(variant, title, message) {
        this.dispatchEvent(new ShowToastEvent({ variant, title, message }));
    }
}

/** Keeps only the Id and editable fields, and turns empty inputs into nulls. */
export function toApexRecord(draft) {
    const record = { Id: draft.Id };
    EDITABLE_FIELDS.forEach((field) => {
        if (Object.prototype.hasOwnProperty.call(draft, field)) {
            let value = draft[field];
            if (value === '' || value === undefined) {
                value = null;
            } else if (field === 'Amount' && value !== null) {
                value = Number(value);
            }
            record[field] = value;
        }
    });
    return record;
}

/** Builds the lightning-datatable "errors" object from failed row results. */
export function buildTableErrors(failedResults, records) {
    if (!failedResults.length) {
        return undefined;
    }
    const names = new Map(records.map((record) => [record.Id, record.Name]));
    const rows = {};
    const tableMessages = [];
    failedResults.forEach((result) => {
        rows[result.recordId] = {
            title: 'This row was not saved',
            messages: result.messages,
            fieldNames: result.fieldNames
        };
        tableMessages.push(`${names.get(result.recordId) || result.recordId}: ${result.messages.join(' ')}`);
    });
    return {
        rows,
        table: { title: 'Some rows were not saved', messages: tableMessages }
    };
}

function todayIso() {
    const now = new Date();
    const month = String(now.getMonth() + 1).padStart(2, '0');
    const day = String(now.getDate()).padStart(2, '0');
    return `${now.getFullYear()}-${month}-${day}`;
}

function reduceError(error) {
    if (!error) {
        return 'Unknown error';
    }
    if (Array.isArray(error.body)) {
        return error.body.map((entry) => entry.message).join(', ');
    }
    return error.body?.message || error.message || 'Unknown error';
}

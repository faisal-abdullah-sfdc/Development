import { createElement } from '@lwc/engine-dom';
import OpportunityQuickEditor, { toApexRecord, buildTableErrors } from 'c/opportunityQuickEditor';
import { getObjectInfo, getPicklistValues } from 'lightning/uiObjectInfoApi';
import getOpenOpportunities from '@salesforce/apex/OpportunityQuickEditController.getOpenOpportunities';
import saveOpportunities from '@salesforce/apex/OpportunityQuickEditController.saveOpportunities';

jest.mock(
    '@salesforce/apex/OpportunityQuickEditController.getOpenOpportunities',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

jest.mock(
    '@salesforce/apex/OpportunityQuickEditController.saveOpportunities',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

jest.mock(
    'lightning/uiRecordApi',
    () => ({ notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve()) }),
    { virtual: true }
);

const ACCOUNT_ID = '001000000000001AAA';
const OPP_A = '006000000000001AAA';
const OPP_B = '006000000000002AAA';

const OPPORTUNITIES = [
    { Id: OPP_A, Name: 'Overdue Deal', StageName: 'Prospecting', Amount: 1000, CloseDate: '2020-01-15', NextStep: null },
    { Id: OPP_B, Name: 'Future Deal', StageName: 'Qualification', Amount: 2500, CloseDate: '2099-06-30', NextStep: 'Demo' }
];

const OBJECT_INFO = {
    defaultRecordTypeId: '012000000000000AAA',
    fields: {
        StageName: { updateable: true },
        Amount: { updateable: true },
        CloseDate: { updateable: true },
        NextStep: { updateable: false }
    }
};

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createComponent() {
    const element = createElement('c-opportunity-quick-editor', { is: OpportunityQuickEditor });
    element.recordId = ACCOUNT_ID;
    document.body.appendChild(element);
    return element;
}

const table = (element) => element.shadowRoot.querySelector('c-quick-edit-datatable');

describe('c-opportunity-quick-editor', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the open opportunities, the pipeline total and the overdue count', async () => {
        const element = createComponent();
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        const datatable = table(element);
        expect(datatable).not.toBeNull();
        expect(datatable.data).toHaveLength(2);
        expect(element.shadowRoot.querySelector('lightning-formatted-number').value).toBe(3500);
        expect(element.shadowRoot.querySelector('.overdue').textContent).toContain('1 past close date');
        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('Open Opportunities (2)');
    });

    it('flags rows whose close date has passed', async () => {
        const element = createComponent();
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        const [overdue, future] = table(element).data;
        expect(overdue.closeDateClass).toBe('slds-text-color_error');
        expect(overdue.closeDateIcon).toBe('utility:warning');
        expect(future.closeDateClass).toBe('');
        expect(overdue.nameUrl).toBe(`/${OPP_A}`);
    });

    it('only makes columns editable when the user can edit the field', async () => {
        const element = createComponent();
        getObjectInfo.emit(OBJECT_INFO);
        getPicklistValues.emit({ values: [{ label: 'Prospecting', value: 'Prospecting' }, { label: 'Closed Won', value: 'Closed Won' }] });
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        const columns = Object.fromEntries(table(element).columns.map((column) => [column.fieldName, column]));
        expect(columns.StageName.editable).toBe(true);
        expect(columns.StageName.type).toBe('picklist');
        expect(columns.StageName.typeAttributes.options).toHaveLength(2);
        expect(columns.Amount.editable).toBe(true);
        expect(columns.CloseDate.editable).toBe(true);
        expect(columns.NextStep.editable).toBe(false);
        expect(columns.nameUrl.editable).toBeUndefined();
    });

    it('shows a message when the account has no open opportunities', async () => {
        const element = createComponent();
        getOpenOpportunities.emit([]);
        await flushPromises();

        expect(table(element)).toBeNull();
        expect(element.shadowRoot.querySelector('.empty').textContent).toContain('No open opportunities');
    });

    it('shows the error when opportunities cannot be loaded', async () => {
        const element = createComponent();
        getOpenOpportunities.error({ message: 'Insufficient access' });
        await flushPromises();

        expect(table(element)).toBeNull();
        expect(element.shadowRoot.querySelector('.load-error').textContent).toContain('Insufficient access');
    });

    it('saves all edited rows and confirms with a toast', async () => {
        saveOpportunities.mockResolvedValue([
            { recordId: OPP_A, success: true, messages: [], fieldNames: [] },
            { recordId: OPP_B, success: true, messages: [], fieldNames: [] }
        ]);
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        table(element).dispatchEvent(
            new CustomEvent('save', {
                detail: { draftValues: [{ Id: OPP_A, StageName: 'Negotiation/Review' }, { Id: OPP_B, Amount: '4000' }] }
            })
        );
        await flushPromises();

        expect(saveOpportunities).toHaveBeenCalledWith({
            records: [
                { Id: OPP_A, StageName: 'Negotiation/Review' },
                { Id: OPP_B, Amount: 4000 }
            ]
        });
        expect(table(element).draftValues).toEqual([]);
        expect(table(element).errors).toBeUndefined();
        expect(toastHandler).toHaveBeenCalledTimes(1);
        expect(toastHandler.mock.calls[0][0].detail.variant).toBe('success');
        expect(toastHandler.mock.calls[0][0].detail.title).toBe('2 opportunities saved');
    });

    it('keeps failed rows in edit mode and shows their errors', async () => {
        saveOpportunities.mockResolvedValue([
            { recordId: OPP_A, success: true, messages: [], fieldNames: [] },
            { recordId: OPP_B, success: false, messages: ['Close Date is required.'], fieldNames: ['CloseDate'] }
        ]);
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        table(element).dispatchEvent(
            new CustomEvent('save', {
                detail: { draftValues: [{ Id: OPP_A, NextStep: 'Call' }, { Id: OPP_B, CloseDate: '' }] }
            })
        );
        await flushPromises();

        expect(saveOpportunities.mock.calls[0][0].records[1]).toEqual({ Id: OPP_B, CloseDate: null });
        expect(table(element).draftValues).toEqual([{ Id: OPP_B, CloseDate: '' }]);
        expect(table(element).errors.rows[OPP_B].fieldNames).toEqual(['CloseDate']);
        expect(table(element).errors.table.messages[0]).toBe('Future Deal: Close Date is required.');
        const variants = toastHandler.mock.calls.map(([event]) => event.detail.variant);
        expect(variants).toEqual(['success', 'error']);
    });

    it('shows an error toast when the save call fails', async () => {
        saveOpportunities.mockRejectedValue({ body: { message: 'You can save at most 200 rows at a time.' } });
        const element = createComponent();
        const toastHandler = jest.fn();
        element.addEventListener('lightning__showtoast', toastHandler);
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        table(element).dispatchEvent(new CustomEvent('save', { detail: { draftValues: [{ Id: OPP_A, NextStep: 'x' }] } }));
        await flushPromises();

        expect(toastHandler.mock.calls[0][0].detail.variant).toBe('error');
        expect(toastHandler.mock.calls[0][0].detail.message).toBe('You can save at most 200 rows at a time.');
    });

    it('clears edits and errors on cancel', async () => {
        saveOpportunities.mockResolvedValue([{ recordId: OPP_B, success: false, messages: ['Bad'], fieldNames: [] }]);
        const element = createComponent();
        getOpenOpportunities.emit(OPPORTUNITIES);
        await flushPromises();

        table(element).dispatchEvent(new CustomEvent('save', { detail: { draftValues: [{ Id: OPP_B, NextStep: 'x' }] } }));
        await flushPromises();
        expect(table(element).errors).toBeDefined();

        table(element).dispatchEvent(new CustomEvent('cancel'));
        await flushPromises();
        expect(table(element).draftValues).toEqual([]);
        expect(table(element).errors).toBeUndefined();
    });
});

describe('helpers', () => {
    it('toApexRecord keeps only the Id and editable fields', () => {
        expect(toApexRecord({ Id: OPP_A, Name: 'Hack', Description: 'x', Amount: '12.5', NextStep: '' })).toEqual({
            Id: OPP_A,
            Amount: 12.5,
            NextStep: null
        });
    });

    it('buildTableErrors returns undefined when nothing failed', () => {
        expect(buildTableErrors([], OPPORTUNITIES)).toBeUndefined();
    });
});

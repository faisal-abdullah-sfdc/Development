import LightningDatatable from 'lightning/datatable';
import picklistTemplate from './picklist.html';
import picklistEditTemplate from './picklistEdit.html';

/**
 * lightning-datatable with one extra column type, "picklist", so a picklist
 * field (like Stage) can be edited inline with a dropdown.
 *
 * Column usage:
 *   { fieldName: 'StageName', type: 'picklist', editable: true,
 *     typeAttributes: { options: [{ label, value }] } }
 */
export default class QuickEditDatatable extends LightningDatatable {
    static customTypes = {
        picklist: {
            template: picklistTemplate,
            editTemplate: picklistEditTemplate,
            standardCellLayout: true,
            typeAttributes: ['options']
        }
    };
}

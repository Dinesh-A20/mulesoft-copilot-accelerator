import { LightningElement } from 'lwc';
import { subscribe, onError } from 'lightning/empApi';
import submitRequest from '@salesforce/apex/ArchiveConsumerController.submitRequest';
import getStatus from '@salesforce/apex/ArchiveConsumerController.getStatus';
import getAuthorizedResult from '@salesforce/apex/ArchiveConsumerController.getAuthorizedResult';

export default class ArchiveViewer extends LightningElement {
  operation = 'SEARCH';
  objectType = 'Account';
  salesforceId = '';
  nameFilter = '';
  createdFrom = '';
  createdTo = '';
  reference;
  status = '';
  result = '';
  records = [];
  resultMessage = '';
  busy = false;
  pollHandle;
  subscription;

  get operationOptions() {
    return [{ label: 'Search', value: 'SEARCH' }, { label: 'Get by Id', value: 'GET_BY_ID' }];
  }

  get objectOptions() {
    return [{ label: 'Account', value: 'Account' }, { label: 'Opportunity', value: 'Opportunity' }];
  }

  connectedCallback() {
    subscribe('/event/Archive_Completion__e', -1, (message) => {
      if (message?.data?.payload?.Request_Reference__c === this.reference) {
        this.refreshStatus();
      }
    }).then((response) => {
      this.subscription = response;
    }).catch(() => {});
    onError(() => this.startPolling());
  }

  disconnectedCallback() {
    clearInterval(this.pollHandle);
  }

  handleOperationChange(event) { this.operation = event.detail.value; }
  handleObjectChange(event) { this.objectType = event.detail.value; }
  handleIdChange(event) { this.salesforceId = event.target.value; }
  handleNameChange(event) { this.nameFilter = event.target.value; }
  handleCreatedFromChange(event) { this.createdFrom = event.target.value; }
  handleCreatedToChange(event) { this.createdTo = event.target.value; }

  async submit() {
    this.busy = true;
    this.result = '';
    this.records = [];
    this.resultMessage = '';
    const request = this.operation === 'GET_BY_ID'
      ? { objectType: this.objectType, salesforceId: this.salesforceId, taskPageSize: 25 }
      : {
          objectTypes: [this.objectType],
          name: this.nameFilter || undefined,
          createdFrom: this.createdFrom || undefined,
          createdTo: this.createdTo || undefined,
          pageSize: 25
        };
    try {
      const receipt = await submitRequest({ operation: this.operation, requestJson: JSON.stringify(request) });
      this.reference = receipt.reference;
      this.status = receipt.state;
      this.startPolling();
    } catch (error) {
      this.status = this.errorMessage(error);
      this.busy = false;
    }
  }

  startPolling() {
    if (this.pollHandle) {
      return;
    }
    this.pollHandle = setInterval(() => this.refreshStatus(), 1000);
  }

  async refreshStatus() {
    if (!this.reference) {
      return;
    }
    try {
      const receipt = await getStatus({ reference: this.reference });
      this.status = receipt.state;
      if (receipt.state === 'READY') {
        clearInterval(this.pollHandle);
        this.pollHandle = undefined;
        this.showResult(await getAuthorizedResult({ reference: this.reference }));
        this.busy = false;
      } else if (receipt.state === 'FAILED' || receipt.state === 'EXPIRED') {
        clearInterval(this.pollHandle);
        this.pollHandle = undefined;
        this.busy = false;
      }
    } catch (error) {
      this.status = this.errorMessage(error);
      if (!this.pollHandle) {
        this.busy = false;
      }
    }
  }

  showResult(serialized) {
    const response = JSON.parse(serialized);
    if (!response || !Array.isArray(response.items)) {
      throw new Error('The archive result has an invalid format.');
    }

    const records = response.items.map((item, index) => {
      if (!item || typeof item !== 'object' || Array.isArray(item)) {
        throw new Error('The archive result has an invalid record.');
      }
      if (item.tasks != null && !Array.isArray(item.tasks)) {
        throw new Error('The archive result has an invalid Task list.');
      }
      const tasks = (item.tasks || []).map((task, taskIndex) => {
        if (!task || typeof task !== 'object' || Array.isArray(task)) {
          throw new Error('The archive result has an invalid Task.');
        }
        return { key: `${index}-task-${taskIndex}`, fields: this.resultFields(task) };
      });
      return {
        key: `record-${index}`,
        title: item.name || item.objectType || 'Archived record',
        fields: this.resultFields(item),
        hasTaskList: Array.isArray(item.tasks),
        hasTasks: tasks.length > 0,
        tasks
      };
    });

    this.records = records;
    this.resultMessage = records.length === 0 ? (response.message || 'No archived record found') : '';
    this.result = JSON.stringify(response, null, 2);
  }

  resultFields(record) {
    const labels = {
      id: 'Salesforce Id',
      objectType: 'Object',
      name: 'Name',
      createdDate: 'Created date',
      lastModifiedDate: 'Last modified date',
      isSoftDeleted: 'Soft deleted',
      archiveRevision: 'Archive revision'
    };
    return Object.entries(record)
      .filter(([name]) => name !== 'tasks')
      .map(([name, value]) => ({
        key: name,
        label: labels[name] || name,
        value: value === null ? 'null' : value === '' ? '(empty)' :
          typeof value === 'object' ? JSON.stringify(value) : String(value)
      }));
  }

  errorMessage(error) {
    return error?.body?.message || error?.message || 'Archive request failed.';
  }
}

import { LightningElement } from 'lwc';
import submitOperatorCommand from '@salesforce/apex/ArchiveConsumerController.submitOperatorCommand';
import getOperatorResult from '@salesforce/apex/ArchiveConsumerController.getOperatorResult';

export default class ArchiveOperator extends LightningElement {
  failedItemId = '';
  reference;
  message = '';
  busy = false;

  handleItemChange(event) {
    this.failedItemId = event.target.value;
  }

  async runArchive() {
    await this.submit('MANUAL_ARCHIVE', {});
  }

  async replayItem() {
    await this.submit('FAILED_ITEM_REPLAY', { selectedItemId: this.failedItemId });
  }

  async submit(commandKind, request) {
    this.busy = true;
    try {
      const receipt = await submitOperatorCommand({
        commandKind,
        requestJson: JSON.stringify(request)
      });
      this.reference = receipt.reference;
      this.message = `${receipt.state}: ${receipt.reference}`;
    } catch (error) {
      this.message = error?.body?.message || error?.message || 'Operator command failed.';
    } finally {
      this.busy = false;
    }
  }

  async refreshStatus() {
    this.busy = true;
    try {
      const receipt = await submitOperatorCommand({
        commandKind: 'STATUS',
        requestJson: JSON.stringify({})
      });
      this.reference = receipt.reference;
      this.message = `${receipt.state}: ${receipt.reference}`;
      setTimeout(async () => {
        try {
          this.message = await getOperatorResult({ reference: this.reference });
          this.busy = false;
        } catch {
          this.busy = false;
        }
      }, 3000);
    } catch (error) {
      this.message = error?.body?.message || error?.message || 'Status request failed.';
      this.busy = false;
    }
  }
}

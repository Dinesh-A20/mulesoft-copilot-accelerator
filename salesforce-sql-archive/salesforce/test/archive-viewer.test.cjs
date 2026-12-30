const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const sourcePath = path.join(__dirname, '..', 'force-app', 'main', 'default', 'lwc', 'archiveViewer', 'archiveViewer.js');
const source = fs.readFileSync(sourcePath, 'utf8')
  .replace(/^import .*;\r?\n/gm, '')
  .replace('export default class ArchiveViewer', 'class ArchiveViewer');
const ArchiveViewer = vm.runInNewContext(`${source}\nArchiveViewer`, { LightningElement: class {} });

test('formats records and related tasks without losing response details', () => {
  const viewer = new ArchiveViewer();
  const response = {
    items: [{
      id: '001000000000001AAA',
      objectType: 'Account',
      name: 'Test account',
      isSoftDeleted: false,
      tasks: [{ id: '00T000000000001AAA', name: null }]
    }],
    page: { hasMore: true },
    continuation: { token: 'next' }
  };
  viewer.showResult(JSON.stringify(response));
  assert.equal(viewer.records.length, 1);
  assert.equal(viewer.records[0].title, 'Test account');
  assert.equal(viewer.records[0].hasTasks, true);
  assert.equal(viewer.records[0].fields.find((field) => field.key === 'isSoftDeleted').value, 'false');
  assert.equal(viewer.records[0].tasks[0].fields.find((field) => field.key === 'name').value, 'null');
  assert.deepEqual(JSON.parse(viewer.result), response);
});

test('shows no-match and empty-related-task outcomes', () => {
  const viewer = new ArchiveViewer();
  viewer.showResult(JSON.stringify({ items: [], message: 'No archived record found' }));
  assert.equal(viewer.resultMessage, 'No archived record found');
  viewer.showResult(JSON.stringify({ items: [{ objectType: 'Opportunity', tasks: [] }] }));
  assert.equal(viewer.resultMessage, '');
  assert.equal(viewer.records[0].hasTaskList, true);
  assert.equal(viewer.records[0].hasTasks, false);
});

test('rejects malformed results instead of showing an empty success', () => {
  const viewer = new ArchiveViewer();
  assert.throws(() => viewer.showResult('{"items":{}}'), /invalid format/);
  assert.throws(() => viewer.showResult('{"items":[{"tasks":{}}]}'), /invalid Task list/);
  assert.throws(() => viewer.showResult('not json'));
});

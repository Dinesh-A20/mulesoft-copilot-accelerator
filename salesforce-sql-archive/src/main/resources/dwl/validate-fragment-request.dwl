%dw 2.0
import fail from dw::Runtime
output application/java
var fieldInventory = {
  Account: (p("salesforce.fields.account") splitBy ","),
  Opportunity: (p("salesforce.fields.opportunity") splitBy ","),
  Task: (p("salesforce.fields.task") splitBy ",")
}
var objectType = payload.objectType
var field = payload.field
var fragmentOffset = (payload.fragmentOffset default 0) as Number
var fragmentSize = (payload.fragmentSize default 10000) as Number
---
if (!(["Account", "Opportunity", "Task"] contains objectType)) fail("Unsupported archive object")
else if (!(payload.salesforceId matches /^[A-Za-z0-9]{15}([A-Za-z0-9]{3})?$/)) fail("Invalid Salesforce Id")
else if (!((fieldInventory[objectType] default []) contains field)) fail("Unsupported archive field")
else if (fragmentOffset < 0 or fragmentSize < 1 or fragmentSize > 10000) fail("Invalid fragment bounds")
else if (payload.archiveRevision == null) fail("Archive revision is required")
else {
  objectType: objectType,
  salesforceId: payload.salesforceId,
  field: field,
  fieldPath: "\u0024.\"" ++ field ++ "\"",
  archiveRevision: payload.archiveRevision as Number,
  fragmentOffset: fragmentOffset,
  fragmentSize: fragmentSize
}

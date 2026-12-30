%dw 2.0
output application/java
import fail from dw::Runtime
var objectType = payload.objectType
var id = payload.salesforceId
var taskPageSize = (payload.taskPageSize default p("sql.pageSize")) as Number
---
if (!(["Account", "Opportunity"] contains objectType)) fail("Unsupported archive object")
else if (! (id matches /^[A-Za-z0-9]{15}([A-Za-z0-9]{3})?$/)) fail("Invalid Salesforce Id")
else if (taskPageSize < 1 or taskPageSize > 100) fail("Invalid pagination")
else {
  objectType: objectType,
  salesforceId: id,
  taskPageSize: taskPageSize,
  taskCursorToken: payload.taskCursorToken,
  archiveRevision: payload.archiveRevision
}

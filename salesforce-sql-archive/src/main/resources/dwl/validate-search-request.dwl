%dw 2.0
output application/java
import fail from dw::Runtime
var objectTypes = (payload.objectTypes default [payload.objectType]) filter ((v) -> v != null)
var pageSize = (payload.pageSize default p("sql.pageSize")) as Number
var modifiedFrom = payload.modifiedFrom
var modifiedTo = payload.modifiedTo
var createdFrom = payload.createdFrom
var createdTo = payload.createdTo
---
if (isEmpty(objectTypes) or !isEmpty(objectTypes filter ((v) -> !(["Account", "Opportunity"] contains v)))) fail("Unsupported archive object")
else if (sizeOf(objectTypes) > 2) fail("Too many archive objects")
else if (pageSize < 1 or pageSize > 100) fail("Invalid page size")
else if (modifiedFrom != null and modifiedTo != null and (modifiedFrom as DateTime) > (modifiedTo as DateTime)) fail("Invalid modified date range")
else if (createdFrom != null and createdTo != null and (createdFrom as DateTime) > (createdTo as DateTime)) fail("Invalid creation date range")
else if (payload.name == null and modifiedFrom == null and modifiedTo == null and createdFrom == null and createdTo == null) fail("At least one filter is required")
else {
  objectTypes: objectTypes distinctBy ((v) -> v),
  name: payload.name,
  modifiedFrom: modifiedFrom,
  modifiedTo: modifiedTo,
  createdFrom: createdFrom,
  createdTo: createdTo,
  pageSize: pageSize,
  cursorToken: payload.cursorToken,
  archiveRevision: payload.archiveRevision
}

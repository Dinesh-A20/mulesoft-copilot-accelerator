%dw 2.0
output application/json
var items = if (payload.items is Array) payload.items else if (payload.id != null) [payload] else []
---
{
  version: "v1",
  page: payload.page default {
    page: 1,
    pageSize: sizeOf(items),
    total: sizeOf(items),
    totalPages: if (sizeOf(items) == 0) 0 else 1
  },
  items: items map ((item) -> {
    id: item.id,
    objectType: item.objectType,
    name: item.name,
    createdDate: item.createdDate,
    lastModifiedDate: item.lastModifiedDate,
    isSoftDeleted: item.isSoftDeleted default false,
    archiveRevision: item.archiveRevision,
    (absenceAttestation: item.absenceAttestation) if (item.absenceAttestation != null),
    (tasks: item.tasks) if (item.tasks != null)
  }),
  (continuation: payload.continuation) if (payload.continuation != null),
  (message: "No archived record found") if (sizeOf(items) == 0)
}

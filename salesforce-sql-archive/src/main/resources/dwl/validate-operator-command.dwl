%dw 2.0
import fail from dw::Runtime
output application/java
var kind = payload.commandKind
var supportedKinds = ["STATUS", "MANUAL_ARCHIVE", "FAILED_ITEM_REPLAY"]
var expiresAt = payload.commandExpiresUtc
---
if (!(supportedKinds contains kind)) fail("Unsupported operator command")
else if (!(payload.actorId matches /^[A-Za-z0-9]{15}([A-Za-z0-9]{3})?$/)) fail("Invalid operator actor")
else if (payload.commandReference == null or sizeOf(payload.commandReference as String) > 128) fail("Invalid operator command reference")
else if (expiresAt == null or (expiresAt as DateTime) <= (now() >> "UTC")) fail("Operator command expired")
else if (kind == "FAILED_ITEM_REPLAY" and payload.selectedItemId == null) fail("Selected replay item is required")
else {
  commandReference: payload.commandReference as String,
  actorId: payload.actorId as String,
  commandKind: kind,
  selectedItemId: payload.selectedItemId default null,
  commandExpiresUtc: expiresAt as DateTime
}

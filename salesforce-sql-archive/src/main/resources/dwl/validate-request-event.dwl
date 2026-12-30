%dw 2.0
import fail from dw::Runtime
output application/java
var envelope = payload.data default payload
var fields = envelope.payload default envelope
var requestReference = fields.requestReference default fields.Request_Reference__c
var eventUuid = attributes.properties.EventUuid default envelope.event.EventUuid
  default fields.EventUuid default fields.eventUuid
---
if (requestReference == null or sizeOf(requestReference as String) > 128)
  fail("A bounded protected request reference is required")
else {
  requestReference: requestReference as String,
  eventUuid: eventUuid default null
}

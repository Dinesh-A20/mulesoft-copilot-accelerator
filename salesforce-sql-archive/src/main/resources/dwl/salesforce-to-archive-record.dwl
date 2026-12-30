%dw 2.0
import * from dw::core::Strings
import fail from dw::Runtime
output application/java
var objectType = payload.objectType as String default "Unknown"
var sourceId = payload.Id as String default ""
var checksumAlphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ012345"
var checksumBits = [1, 2, 4, 8, 16]
fun checksumCharacter(chars: String) =
  checksumAlphabet[sum((chars splitBy "") map ((char, index) ->
    if (char matches /[A-Z]/) checksumBits[index] else 0
  ))]
fun canonicalId(id: String) =
  if (id matches /^[A-Za-z0-9]{18}$/) id
  else if (id matches /^[A-Za-z0-9]{15}$/)
    id ++ checksumCharacter(id[0 to 4]) ++ checksumCharacter(id[5 to 9]) ++ checksumCharacter(id[10 to 14])
  else fail("Invalid Salesforce identity")
fun utcSqlTimestamp(value) =
  if (value == null) null else ((value as DateTime >> "UTC") as LocalDateTime)
---
{
  objectType: objectType,
  salesforceId: canonicalId(sourceId),
  name: payload.Name default null,
  createdUtc: utcSqlTimestamp(payload.CreatedDate),
  lastModifiedUtc: utcSqlTimestamp(payload.LastModifiedDate),
  systemModstampUtc: utcSqlTimestamp(payload.SystemModstamp default payload.LastModifiedDate),
  parentObjectType:
    if (objectType != "Task") null
    else if (payload.What.Type == "Opportunity" or payload.What.Type == "Account") payload.What.Type
    else null,
  parentSalesforceId:
    if (objectType != "Task") null
    else if (["Account", "Opportunity"] contains (payload.What.Type default "")) payload.WhatId
    else null,
  isSoftDeleted: payload.IsDeleted default false,
  payloadJson: write(payload, "application/json")
}

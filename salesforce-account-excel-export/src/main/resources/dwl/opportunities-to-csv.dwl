%dw 2.0
output application/java
var opportunities = vars.salesforceOpportunities
var rows = opportunities map (opportunity) -> {
    Id: opportunity.Id default "",
    Name: opportunity.Name default "",
    StageName: opportunity.StageName default "",
    CreatedById: opportunity.CreatedById default ""
}
var header = {Id: "Id", Name: "Name", StageName: "StageName", CreatedById: "CreatedById"}
---
[header] ++ rows

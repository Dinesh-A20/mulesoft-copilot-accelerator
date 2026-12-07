%dw 2.0
import * from dw::core::Numbers
import * from dw::core::Strings
output application/java
var opportunity = vars.opportunity
var account = opportunity.Account
var relation = opportunity.OpportunityLineItems default []
var lines = relation.records default relation
var orderedLines = lines orderBy ((line) ->
  leftPad((line.SortOrder default 0) as String, 20, "0") ++ (line.Id default "")
)
fun roundHalfUp(value) =
  if (value >= 0)
    floor(value * 100 + 0.5) / 100
  else
    ceil(value * 100 - 0.5) / 100
var items = orderedLines map ((line, index) -> {
  lineNumber: index + 1,
  sku: line.PricebookEntry.Product2.ProductCode,
  description: line.PricebookEntry.Product2.Name,
  quantity: line.Quantity as Number,
  unitPrice: roundHalfUp(line.UnitPrice as Number),
  lineAmount: roundHalfUp((line.Quantity as Number) * roundHalfUp(line.UnitPrice as Number))
})
---
{
  clientReference: opportunity.Id,
  orderDate: opportunity.CloseDate as String {format: "yyyy-MM-dd"},
  currency: opportunity.CurrencyIsoCode default p("salesforce.org.defaultCurrency"),
  customer: {
    sourceCustomerId: account.Id,
    name: account.Name,
    billingAddress: {
      street: account.BillingStreet,
      city: account.BillingCity,
      state: account.BillingState,
      postalCode: account.BillingPostalCode,
      country: account.BillingCountry
    }
  },
  items: items,
  totalAmount: roundHalfUp(sum(items map $.lineAmount))
}

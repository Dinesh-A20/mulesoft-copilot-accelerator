%dw 2.0
output application/java
var text = write(payload, "application/json")
var maximum = (p("salesforce.requestEvent.maxPieceChars") as Number) default 10000
fun pieces(value: String, position: Number = 0, sequence: Number = 0, result: Array = []) =
  if (position >= sizeOf(value))
    result
  else
    pieces(
      value,
      position + maximum,
      sequence + 1,
      result ++ [{
        sequence: sequence,
        data: value[position to min([position + maximum - 1, sizeOf(value) - 1])],
        final: position + maximum >= sizeOf(value)
      }]
    )
---
if (isEmpty(text)) [{sequence: 0, data: "{}", final: true}] else pieces(text)

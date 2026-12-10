%dw 2.0
output application/json
---
{
  message: "Hello, " ++ vars.greetingName ++ "!"
}

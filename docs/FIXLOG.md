# Fix log

## 2026-12-09 An effect with an empty @name line crashed the app

Symptom: Effect(id:source:) on a header with `// @name` and nothing after it stopped with "Fatal error: Index out of range".
Cause: Effect.text split the value on "|" and read parts[0]; splitting an empty string gives no parts.
Fix: Effect.text returns nil when there is no English, so an empty @name or @summary reads as missing (ParseError.missing).
Rule: Never index the result of split without checking its count; an empty input splits into nothing.


# Fix log

## 2026-12-09 Two effects could share one compiled pipeline

Symptom: none seen yet; EffectRenderer cached pipelines under effect.id + source.hashValue, so two sources whose hashes collide would draw the first effect for both.
Cause: a hash is not an identity: different strings can share a hashValue, and the cache trusted it as one.
Fix: EffectRenderer.cacheKey(for:) is the whole program (prelude + source), so a cache hit means the same text.
Rule: Key a cache on the value itself (or a cryptographic digest), never on hashValue; hashValue is for hash tables, which still compare the keys.

## 2026-12-09 A broken effect vanished from the picker without a word

Symptom: an effect file with a bad header was missing from EffectCatalog.all, with nothing in a test or a log to say why.
Cause: EffectCatalog.all read each file with try? and compactMap, so every error became a silent nil.
Fix: EffectCatalog.loadEach(from:) keeps the failures (EffectCatalog.failures); loadAll() throws a LoadError naming the file; the test everyBundledEffectParses checks every bundled file loads.
Rule: Don't turn a loader's errors into nil with try? when what's loaded ships with the code; keep the error somewhere a test can see it.

## 2026-12-09 An effect with an empty @name line crashed the app

Symptom: Effect(id:source:) on a header with `// @name` and nothing after it stopped with "Fatal error: Index out of range".
Cause: Effect.text split the value on "|" and read parts[0]; splitting an empty string gives no parts.
Fix: Effect.text returns nil when there is no English, so an empty @name or @summary reads as missing (ParseError.missing).
Rule: Never index the result of split without checking its count; an empty input splits into nothing.


# Fix log

## 2026-12-22 Hardening, localization, GPU optimizations and preview features

Symptom: discrete Intel GPUs on macOS rejected `.shared` render-target readback without synchronization; huge dimensions could overflow `width * height * 4`; Windows CRLF `.metal` headers leaked `\r` or failed `@param` parsing; non-finite `@param` bounds (`nan`/`inf`) and `EffectValues.set` values were accepted; `TestPicture.scene(width: 1, height: 1)` divided by zero when `horizon == 0`; `EffectCatalog.folder` force-unwrapped `Bundle.module.resourceURL!`; negative slider ranges jittered horizontally; error overlays and UI text ignored dynamic `@Environment(\.locale)`.
Cause: missing discrete-GPU `.managed` + blit sync path, unchecked dimension multiplication, `.whitespaces` instead of `.whitespacesAndNewlines`, missing `.isFinite` guards, unguarded integer division in `TestPicture.scene`, force unwrap on bundle URL, upper-bound-only slider sizing placeholder, and `Bundle.main`-only localization in SwiftUI views.
Fix: select `.managed` with `blit.synchronize(resource:)` on non-unified-memory Macs; validate dimensions against `1...16384` with `multipliedReportingOverflow`; split headers with `whereSeparator: \.isNewline` (since `\r\n` is a single grapheme cluster in Swift), trim with `.whitespacesAndNewlines`, and require `.isFinite` in `@param` parsing and `EffectValues.set`; clamp `TestPicture.scene` sizes and `horizon = max(1, height * 5 / 8)`; safely unwrap `Bundle.module` resources; localize `EffectRenderer.Failure` and respect `@Environment(\.locale)` via `EffectText.inLanguage(_:)` and locale-aware `EffectParameterSlider.format(_:locale:)`; size sliders against both range endpoints; optimize `crt-tv.metal` and `Prelude.metal`, read GPU output directly into `Data`, bound the pipeline cache (LRU 32) without retaining `CGImage`, and add `previewImage`, before/after comparison, `EffectCatalog.loadMerged(including:)`, and `EffectSettingsStyle` environment injection.
Rule: validate untrusted sizes and floats before allocating or passing to Metal/SwiftUI, never assume unified memory on macOS, and let SwiftUI views follow `@Environment(\.locale)`.

## 2026-12-21 Handheld LCD tinted the picture

Symptom: at 4×, a blue sky came out teal; flat grey averaged 0.76 red, 1.07 green and 0.86 blue.
Cause: each stripe was switched on or off at the screen pixel's centre, so at scales that aren't multiples of 3 the colours got unequal shares, and the dark gap always fell on red. Bright colours lost more: their lit stripe passed white and was cut.
Fix: gap and stripes are measured by the part of the screen pixel they cover, the stripes share what the gap leaves, and a stripe is only as strong as its colour has room for below white.
Rule: Test a mask's average colour at several scales, on mid grey and on a bright colour; a look at total brightness misses a tint.

## 2026-12-21 The CRT effects brightened the picture

Symptom: mid grey came out 1.5× as bright through Arcade CRT and 1.28× through Living room TV, so light skies washed out.
Cause: the two scanline beams added up to more than 1 and nothing divided by their sum over a line; Arcade CRT's default brightness of 1.25 came on top.
Fix: sk_scanlines in the prelude (shared by both) divides by the beam's energy; Arcade CRT's default brightness is 1.1.
Rule: Normalize a filter's weights to 1 before adding a brightness control.

## 2026-12-21 Preview fixes: two on screen, a new size, Restore Defaults

Symptom: none reported. Two previews on screen could cancel each other's request, a preview kept its old picture when its size changed, and Restore Defaults stayed on after a slider went back to its default.
Cause: one "newest request" counter for every preview; the size wasn't in the task's id; isDefault looked for missing keys, not equal values.
Fix: render(preview:) counts requests per preview, the size and scale are in PreviewKey, and isDefault compares to the slider's two decimals.
Rule: "Latest wins" needs a key for whose latest it is.

## 2026-12-09 everyStringHasFrench failed on CI only: no fr.lproj in the ShaderKitUI bundle

Symptom: swift test passed here and failed on GitHub CI (run 48428509404) at ShaderKitUITests.swift:27: bundle.path(forResource: "fr", ofType: "lproj") was nil.
Cause: the macos-26 runner's default toolchain (Swift 6.3.3) builds with SwiftPM's native build system, which copies Localizable.xcstrings into the bundle as it is ("Copying Localizable.xcstrings"); Swift 6.4 here (swiftbuild, Xcode 27.2) and Xcode compile it into fr.lproj. Apps built here or in Xcode get their French; only the test's way of looking differed.
Fix: the test reads Sources/ShaderKitUI/Resources/Localizable.xcstrings and checks every Text/String(localized:) key with bundle: .module has a French value, as LauncherKit, AchievementsKit and LogKit do.
Rule: Check a string catalog's translations by reading the .xcstrings, not the built bundle; what lands in the bundle depends on the toolchain.

## 2026-12-09 A @param line written with tabs made the effect fail to load

Symptom: an effect whose header said `//\t@param\tgrid\t0\t1\t0.5 | Grid` was left out with "Can't read the parameter line", and `//\t@name` was not seen at all.
Cause: Effect(id:source:) looked for the exact text "// @" and split the numbers on " " only, so a tab was part of a number.
Fix: the header accepts any whitespace between "//" and "@", and splits the parameter numbers on whitespace (split(whereSeparator: \.isWhitespace)).
Rule: When parsing text a person types, split on whitespace (\.isWhitespace), never on a literal space.

## 2026-12-09 Two parameters with one id shared one slider value

Symptom: none seen yet; an effect with two `@param` lines named the same loaded, and a host keyed by id (`crt-arcade.scanlines`) gave both the same value, so the second slider moved the first.
Cause: Effect(id:source:) appended every @param line without checking its id was new; the catalogue test checked the bundled files only.
Fix: Effect(id:source:) throws ParseError.duplicateParameter(id) on the second line with an id already used.
Rule: When values are stored by id, reject a duplicate id where the list is built, not in a test of today's data.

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


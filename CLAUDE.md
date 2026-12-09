# ShaderKit

Our own Metal picture effects (MSL source, compiled at runtime), their contract, catalogue and a Swift
renderer for previews and tests. See README.md.

- Effects live in `Sources/ShaderKit/Effects/*.metal`, copied as text (`.copy`), never compiled by SwiftPM.
- `SKUniforms` in Prelude.metal is 56 bytes and must match `EffectRenderer.Uniforms` and every host
  (Metroid Advance Launcher Plus's `metal_effect.mm`). Change all of them together.
- Every effect has English and French names and a credit; only our own code or code whose licence allows it.
- Two libraries: `ShaderKit` (no SwiftUI) and `ShaderKitUI` (`Sources/ShaderKitUI`, the Effects settings
  views, strings in `Resources/Localizable.xcstrings`, English and French). Apps show effect text with
  `inAppLanguage`, and preview with `EffectPreviewRenderer` (off the main actor), never `EffectRenderer` on main.
- Check: `swift build && swift test` with no warnings, the iOS build
  (`xcodebuild -scheme ShaderKit-Package -destination 'generic/platform=iOS Simulator' build`), then CI on macOS (`.github/workflows/ci.yml`).
  `RendererTests` skip themselves without a Metal device (`SHADERKIT_SKIP_RENDERER=1` forces the skip);
  catalogue and contract tests always run. Bug fixes go in `docs/FIXLOG.md`. Look at the previews with `SHADERKIT_SHEET=<folder> swift test --filter writeSheet`.
- Repo: matguitarist/ShaderKit. Release: tag X.Y.Z and `gh release create`; apps take it `from:` a tag.

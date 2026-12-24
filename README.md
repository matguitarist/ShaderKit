# ShaderKit

Our own picture effects for apps that draw with Metal, written in Metal Shading Language and compiled
where they run (`MTLDevice.makeLibrary(source:)`), so a player needs no Xcode.

- **Effects**: Handheld LCD (pixel grid and color stripes), Handheld colors (a Game Boy Advance screen's
  muted colors, with a light grid), Arcade CRT (scanlines, aperture grille,
  curvature), Living room TV (soft picture, colour bleed, dark corners), Rounded pixels (the Scale2x rule).
- **The contract** (`Effects/Prelude.metal`): the host draws a rectangle with `sk_vertex` and the effect's
  `sk_fragment`, the picture in texture 0, `SKUniforms` (sizes, eight parameters, frame, time) in
  fragment buffer 4.
- **The catalogue**: each effect's header names it in English and French, credits it and lists its
  parameters (`// @param id low high default | Name | Nom`; spaces or tabs, each id once). Show the
  names with `EffectText.inAppLanguage` (the app's own language, not the Mac's) or `resolved(for:)`. `EffectCatalog.all` leaves out an effect
  that doesn't load and lists it in `EffectCatalog.failures`; `EffectCatalog.loadAll()` throws a
  `LoadError` naming the file instead, and `loadAll(from:)` / `loadEach(from:)` read another folder.
- **EffectRenderer**: draws a picture through an effect off screen, for tests and tools. It waits for
  the GPU, so never call it on the main actor in an app.
- **EffectPreviewRenderer** (an actor): the same off the main actor, for settings previews. It keeps
  the compiled effect and the picture's texture between calls, and `render` returns nil for a request
  a newer one overtook, so a moving slider only draws its latest value.
- **TestPicture**: a made-up pixel-art scene to preview on, so a preview never needs a game's art.

- **ShaderKitUI** (a second library, SwiftUI): `EffectSettingsSection` (picker, live preview, summary,
  sliders, Restore Defaults, your footer) bound to an effect id and one `[String: Float]` keyed
  `"<effect>.<parameter>"`; `EffectPreview`, `EffectParameterSlider` and `EffectValues` on their own;
  `EffectSettingsStyle` for sizes and spacing. English and French.

macOS 14 or iOS 17 or later. `ShaderKit` itself has no SwiftUI.

## Add it to an app

SwiftPM (`Package.swift`):

```swift
.package(url: "https://github.com/matguitarist/ShaderKit", from: "0.4.1"),
// core target (Metal, no SwiftUI):
.product(name: "ShaderKit", package: "ShaderKit"),
// app target (SwiftUI previews and Settings section):
.product(name: "ShaderKitUI", package: "ShaderKit"),
```

## Hosts

An Effects tab with ShaderKitUI, the choice kept by the app (here GBALauncherKit's `EffectSettings`):

```swift
EffectSettingsSection(effectID: $settings.effectID, values: $settings.values) {
    Text("An effect replaces Display › Scaling.")
}
.disabled(model.isPlaying)
```

- Metroid Advance Launcher Plus: its `metal-effects` patch adds `metal_effect.mm` to gbarecomp, which
  compiles the program named by `GBARECOMP_METAL_EFFECT` and draws each frame through it with SDL2's
  Metal encoder.

## Add an effect

Write `Sources/ShaderKit/Effects/<id>.metal` with its header and `sk_fragment`, add the id to
`EffectCatalog.all`'s order, and run `swift test`. `SHADERKIT_SHEET=<folder> swift test` writes each
effect's preview as a PNG to look at.

## License

MIT.

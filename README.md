# ShaderKit

Our own picture effects for apps that draw with Metal, written in Metal Shading Language and compiled
where they run (`MTLDevice.makeLibrary(source:)`), so a player needs no Xcode.

- **Effects**: Handheld LCD (pixel grid and colour stripes), Arcade CRT (scanlines, aperture grille,
  curvature), Living room TV (soft picture, colour bleed, dark corners), Rounded pixels (the Scale2x rule).
- **The contract** (`Effects/Prelude.metal`): the host draws a rectangle with `sk_vertex` and the effect's
  `sk_fragment`, the picture in texture 0, `SKUniforms` (sizes, eight parameters, frame, time) in
  fragment buffer 4.
- **The catalogue**: each effect's header names it in English and French, credits it and lists its
  parameters (`// @param id low high default | Name | Nom`). `EffectCatalog.all` leaves out an effect
  that doesn't load and lists it in `EffectCatalog.failures`; `EffectCatalog.loadAll()` throws a
  `LoadError` naming the file instead, and `loadAll(from:)` / `loadEach(from:)` read another folder.
- **EffectRenderer**: draws a picture through an effect off screen, for previews in settings and tests.
- **TestPicture**: a made-up pixel-art scene to preview on, so a preview never needs a game's art.

macOS 14 or iOS 17 or later. No SwiftUI.

## Hosts

- Metroid Advance Launcher Plus: its `metal-effects` patch adds `metal_effect.mm` to gbarecomp, which
  compiles the program named by `GBARECOMP_METAL_EFFECT` and draws each frame through it with SDL2's
  Metal encoder.

## Add an effect

Write `Sources/ShaderKit/Effects/<id>.metal` with its header and `sk_fragment`, add the id to
`EffectCatalog.all`'s order, and run `swift test`. `SHADERKIT_SHEET=<folder> swift test` writes each
effect's preview as a PNG to look at.

## License

MIT.

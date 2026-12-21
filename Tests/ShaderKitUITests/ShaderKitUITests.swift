import Foundation
import ShaderKit
import SwiftUI
import Testing
@testable import ShaderKitUI

struct EffectValuesTests {
    @Test func valuesAreKeptPerEffectClampedWithDefaults() throws {
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let crt = try #require(EffectCatalog.effect(id: "crt-arcade"))
        let grid = try #require(lcd.parameters.first { $0.id == "grid" })
        var values: [String: Float] = ["crt-arcade.scanlines": 0.2]
        #expect(EffectValues.isDefault(lcd, in: values))
        EffectValues.set(9, for: grid, of: lcd, in: &values)
        #expect(values["lcd-grid.grid"] == grid.range.upperBound)
        #expect(EffectValues.values(for: lcd, in: values)["grid"] == grid.range.upperBound)
        #expect(EffectValues.values(for: lcd, in: values).count == lcd.parameters.count)
        #expect(!EffectValues.isDefault(lcd, in: values))
        EffectValues.restoreDefaults(of: lcd, in: &values)
        #expect(EffectValues.isDefault(lcd, in: values))
        #expect(values == ["crt-arcade.scanlines": 0.2])   // the other effect keeps its own
        #expect(EffectValues.values(for: crt, in: values)["scanlines"] == 0.2)
    }

    @Test func aSliderBackAtItsDefaultLeavesNothingToRestore() throws {
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let grid = try #require(lcd.parameters.first { $0.id == "grid" })
        var values: [String: Float] = [:]
        EffectValues.set(grid.defaultValue + 0.1, for: grid, of: lcd, in: &values)
        #expect(!EffectValues.isDefault(lcd, in: values))
        EffectValues.set(grid.defaultValue + 0.002, for: grid, of: lcd, in: &values)   // shows as the default
        #expect(EffectValues.isDefault(lcd, in: values))
    }

    @Test func aPreviewAtAnotherSizeIsDrawnAgain() throws {
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let key = EffectPreview.PreviewKey(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 2)
        #expect(key != .init(effect: lcd, values: [:], size: CGSize(width: 480, height: 320), scale: 2))
        #expect(key != .init(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 1))
    }

    // Reads the catalog itself, as the other kits do: a SwiftPM without the new build system (Swift 6.3 on
    // the CI runner) copies the .xcstrings into the bundle as it is, with no fr.lproj to look in.
    @Test func everyStringHasFrench() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/ShaderKitUI")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: sources.appending(path: "Resources/Localizable.xcstrings"))) as? [String: Any]
        let strings = try #require(catalog?["strings"] as? [String: [String: Any]])
        let pattern = try Regex(#"(?:Text|String)\((?:localized: )?"((?:[^"\\]|\\.)*)",\s*bundle: \.module"#)
        var missing: [String] = []
        var seen = 0
        for name in try FileManager.default.contentsOfDirectory(atPath: sources.path) where name.hasSuffix(".swift") {
            let text = try String(contentsOf: sources.appending(path: name), encoding: .utf8)
            for match in text.matches(of: pattern) {
                let key = try #require(match.output[1].substring).replacing("\\'", with: "'")
                seen += 1
                let french = (strings[String(key)]?["localizations"] as? [String: Any])?["fr"] as? [String: Any]
                let value = (french?["stringUnit"] as? [String: Any])?["value"] as? String ?? ""
                if value.isEmpty || value == String(key) { missing.append("\(name): \(key)") }
            }
        }
        #expect(seen >= 5, "found only \(seen) strings: the pattern no longer matches")
        #expect(missing.isEmpty, "no French for: \(missing)")
    }

    @MainActor @Test func theViewsBuild() throws {
        let effect = try #require(EffectCatalog.all.first)
        _ = EffectSettingsSection(effectID: .constant(effect.id), values: .constant([:])).body
        _ = EffectSettingsSection(effectID: .constant(nil), values: .constant([:]), style: .init(cornerRadius: 6)) { Text(verbatim: "f") }.body
        _ = EffectPreview(effect: effect, values: [:]).body
        #expect(EffectParameterSlider.format(0.5).hasSuffix("50"))
    }
}

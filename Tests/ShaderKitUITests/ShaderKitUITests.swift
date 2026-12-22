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

    @Test func setRejectsNonFiniteValues() throws {
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let grid = try #require(lcd.parameters.first { $0.id == "grid" })
        var values: [String: Float] = [:]
        EffectValues.set(.nan, for: grid, of: lcd, in: &values)
        EffectValues.set(.infinity, for: grid, of: lcd, in: &values)
        EffectValues.set(-.infinity, for: grid, of: lcd, in: &values)
        #expect(values.isEmpty)

        EffectValues.set(0.75, for: grid, of: lcd, in: &values)
        EffectValues.set(.nan, for: grid, of: lcd, in: &values)
        EffectValues.set(.infinity, for: grid, of: lcd, in: &values)
        #expect(values["lcd-grid.grid"] == 0.75)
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

    @Test func aPreviewAtAnotherSizeOrImageIsDrawnAgain() throws {
        let lcd = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let key = EffectPreview.PreviewKey(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 2)
        #expect(key != .init(effect: lcd, values: [:], size: CGSize(width: 480, height: 320), scale: 2))
        #expect(key != .init(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 1))
        let imgA = TestPicture.scene(width: 16, height: 16)
        let imgB = TestPicture.scene(width: 16, height: 16)
        let keyA = EffectPreview.PreviewKey(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 2, previewImage: imgA)
        let keyB = EffectPreview.PreviewKey(effect: lcd, values: [:], size: CGSize(width: 360, height: 240), scale: 2, previewImage: imgB)
        #expect(key != keyA)
        #expect(keyA != keyB)
    }

    @Test func sliderFormattingAndNegativeSizingRespectLocale() {
        let en = Locale(identifier: "en_US")
        let fr = Locale(identifier: "fr_FR")
        #expect(EffectParameterSlider.format(0.5, locale: en) == "0.50")
        #expect(EffectParameterSlider.format(0.5, locale: fr) == "0,50")
        #expect(EffectParameterSlider.format(-1.0, locale: en) == "-1.00")
        #expect(EffectParameterSlider.format(-1.0, locale: fr) == "-1,00")

        let negEn = EffectParameterSlider.sizingPlaceholder(for: -1...1, locale: en)
        #expect(negEn == "-8.88")
        #expect(negEn.count >= EffectParameterSlider.format(-1.0, locale: en).count)

        let negFr = EffectParameterSlider.sizingPlaceholder(for: -1...1, locale: fr)
        #expect(negFr == "-8,88")

        let asymmetric = EffectParameterSlider.sizingPlaceholders(for: -1...10, locale: en)
        #expect(asymmetric.contains("-8.88"))
        #expect(asymmetric.contains("88.88"))

        let positiveOnly = EffectParameterSlider.sizingPlaceholders(for: 0...1, locale: en)
        #expect(positiveOnly == ["8.88"])
    }

    @Test func previewFailureMessagesLocalizeInEnglishAndFrench() {
        let en = Locale(identifier: "en")
        let fr = Locale(identifier: "fr")
        #expect(EffectPreview.failureMessage(for: .noDevice, locale: en) == "This device can't draw the preview.")
        #expect(EffectPreview.failureMessage(for: .noDevice, locale: fr) == "Cet appareil ne peut pas afficher l’aperçu.")

        let compile = EffectPreview.PreviewFailure.renderer(.compile(effect: "lcd-grid", message: "boom"))
        #expect(EffectPreview.failureMessage(for: compile, locale: en) == "The effect lcd-grid doesn't compile: boom")
        #expect(EffectPreview.failureMessage(for: compile, locale: fr) == "L’effet lcd-grid ne se compile pas : boom")

        let render = EffectPreview.PreviewFailure.renderer(.render("no size"))
        #expect(EffectPreview.failureMessage(for: render, locale: en) == "The effect couldn't draw: no size")
        #expect(EffectPreview.failureMessage(for: render, locale: fr) == "Impossible d’afficher l’effet : no size")
    }

    @Test func styleIsEquatableHashableAndEnvironmentInjectable() {
        let a = EffectSettingsStyle(previewSize: CGSize(width: 320, height: 200), previewScale: 2, cornerRadius: 10, spacing: 6)
        let b = EffectSettingsStyle(previewSize: CGSize(width: 320, height: 200), previewScale: 2, cornerRadius: 10, spacing: 6)
        let c = EffectSettingsStyle(cornerRadius: 12)
        #expect(a == b)
        #expect(a != c)
        #expect(Set([a, b, c]).count == 2)

        var env = EnvironmentValues()
        #expect(env.effectSettingsStyle == EffectSettingsStyle())
        env.effectSettingsStyle = a
        #expect(env.effectSettingsStyle == a)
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
        #expect(seen >= 11, "found only \(seen) strings: the pattern no longer matches")
        #expect(missing.isEmpty, "no French for: \(missing)")
    }

    @MainActor @Test func theViewsBuild() throws {
        let effect = try #require(EffectCatalog.all.first)
        let custom = TestPicture.scene(width: 32, height: 24)
        _ = EffectSettingsSection(effectID: .constant(effect.id), values: .constant([:])).body
        _ = EffectSettingsSection(effectID: .constant(nil), values: .constant([:]), style: .init(cornerRadius: 6),
                                  previewImage: custom, showsComparison: true) { Text(verbatim: "f") }.body
        _ = EffectPreview(effect: effect, values: [:], previewImage: custom, showsComparison: true).body
        _ = EffectPreview(effect: effect, values: [:]).effectSettingsStyle(.init(cornerRadius: 12))
        #expect(EffectParameterSlider.format(0.5).hasSuffix("50"))
    }
}

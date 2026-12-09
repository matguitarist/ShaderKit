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

    @Test func everyStringHasFrench() throws {
        let bundle = ShaderKitUIBundle.bundle
        let fr = try #require(bundle.path(forResource: "fr", ofType: "lproj").flatMap(Bundle.init(path:)))
        for key in ["Effect", "None", "Restore Defaults", "Preview of the effect", "This device can't draw the preview."] {
            let french = fr.localizedString(forKey: key, value: nil, table: nil)
            #expect(french != key, "\(key)")
        }
    }

    @MainActor @Test func theViewsBuild() throws {
        let effect = try #require(EffectCatalog.all.first)
        _ = EffectSettingsSection(effectID: .constant(effect.id), values: .constant([:])).body
        _ = EffectSettingsSection(effectID: .constant(nil), values: .constant([:]), style: .init(cornerRadius: 6)) { Text(verbatim: "f") }.body
        _ = EffectPreview(effect: effect, values: [:]).body
        #expect(EffectParameterSlider.format(0.5).hasSuffix("50"))
    }
}

import ShaderKit
import SwiftUI

/// The effect's values as a settings screen keeps them: one dictionary for every effect, keyed
/// "<effect>.<parameter>" ("crt-arcade.scanlines"), so switching back to an effect finds its values.
/// GBALauncherKit's `EffectSettings.values` is kept this way.
public enum EffectValues {
    public static func key(_ parameter: EffectParameter, of effect: Effect) -> String { "\(effect.id).\(parameter.id)" }

    /// The effect's values by parameter id, clamped, with defaults for the ones not chosen.
    public static func values(for effect: Effect, in values: [String: Float]) -> [String: Float] {
        var chosen: [String: Float] = [:]
        for p in effect.parameters { chosen[p.id] = values[key(p, of: effect)] }
        return Dictionary(uniqueKeysWithValues: zip(effect.parameters.map(\.id), effect.values(chosen)))
    }

    /// Sets one value, clamped to the parameter's range.
    public static func set(_ value: Float, for parameter: EffectParameter, of effect: Effect, in values: inout [String: Float]) {
        values[key(parameter, of: effect)] = min(max(value, parameter.range.lowerBound), parameter.range.upperBound)
    }

    /// Forgets the effect's chosen values, so it draws with its defaults (other effects keep theirs).
    public static func restoreDefaults(of effect: Effect, in values: inout [String: Float]) {
        for p in effect.parameters { values[key(p, of: effect)] = nil }
    }

    /// Whether every value of the effect shows as its default, to the slider's two decimals (nothing to restore).
    public static func isDefault(_ effect: Effect, in values: [String: Float]) -> Bool {
        let current = Self.values(for: effect, in: values)
        return effect.parameters.allSatisfy { abs((current[$0.id] ?? $0.defaultValue) - $0.defaultValue) < 0.005 }
    }
}

/// The Form section of an Effects settings tab: a picker (None and each effect), the live preview on
/// ShaderKit's test scene, the effect's summary, a slider per parameter and Restore Defaults.
/// The app keeps the choice where it likes (GBALauncherKit's `EffectSettings` in effect.ini) and adds
/// its own footer, `.disabled` while the game runs, and saving on change.
///
///     EffectSettingsSection(effectID: $settings.effectID, values: $settings.values) {
///         Text("An effect replaces Display › Scaling.")
///     }
public struct EffectSettingsSection<Footer: View>: View {
    @Binding private var effectID: String?
    @Binding private var values: [String: Float]
    private let effects: [Effect]
    private let style: EffectSettingsStyle
    private let footer: Footer

    /// - Parameters:
    ///   - effectID: the chosen effect's id; nil for none.
    ///   - values: every effect's values, keyed "<effect>.<parameter>" (see `EffectValues`).
    ///   - effects: the effects the picker offers, in order.
    ///   - style: sizes and spacing, to match the app's own tokens.
    public init(effectID: Binding<String?>, values: Binding<[String: Float]>, effects: [Effect] = EffectCatalog.all,
                style: EffectSettingsStyle = .init(), @ViewBuilder footer: () -> Footer) {
        _effectID = effectID
        _values = values
        self.effects = effects
        self.style = style
        self.footer = footer()
    }

    private var effect: Effect? { effectID.flatMap { id in effects.first { $0.id == id } } }

    public var body: some View {
        Section {
            Picker(selection: $effectID) {
                Text("None", bundle: .module).tag(String?.none)
                ForEach(effects) { effect in
                    Text(verbatim: effect.name.inAppLanguage).tag(Optional(effect.id))
                }
            } label: {
                Text("Effect", bundle: .module)
            }
            if let effect {
                EffectPreview(effect: effect, values: EffectValues.values(for: effect, in: values), style: style)
                Text(verbatim: effect.summary.inAppLanguage)
                    .foregroundStyle(.secondary)
                ForEach(effect.parameters) { parameter in
                    EffectParameterSlider(parameter: parameter, value: binding(parameter, of: effect), spacing: style.spacing)
                }
                HStack {
                    Spacer()
                    Button {
                        EffectValues.restoreDefaults(of: effect, in: &values)
                    } label: {
                        Text("Restore Defaults", bundle: .module)
                    }
                    .disabled(EffectValues.isDefault(effect, in: values))
                }
            }
        } footer: {
            footer
        }
    }

    private func binding(_ parameter: EffectParameter, of effect: Effect) -> Binding<Float> {
        Binding {
            EffectValues.values(for: effect, in: values)[parameter.id] ?? parameter.defaultValue
        } set: {
            EffectValues.set($0, for: parameter, of: effect, in: &values)
        }
    }
}

public extension EffectSettingsSection where Footer == EmptyView {
    init(effectID: Binding<String?>, values: Binding<[String: Float]>, effects: [Effect] = EffectCatalog.all,
         style: EffectSettingsStyle = .init()) {
        self.init(effectID: effectID, values: values, effects: effects, style: style) { EmptyView() }
    }
}

/// The sizes the effect views use; the defaults match the GBA launchers' tokens (Space.sm, Radius.control).
public struct EffectSettingsStyle: Sendable {
    /// The preview's size in points; it is drawn at `previewScale` pixels per point.
    public var previewSize: CGSize
    /// 2: the 360 × 240 preview is a 720 × 480 picture, the GBA's 240 × 160 at 3×.
    public var previewScale: CGFloat
    public var cornerRadius: CGFloat
    /// Between a slider and its value, and the failure text's padding.
    public var spacing: CGFloat

    public init(previewSize: CGSize = CGSize(width: 360, height: 240), previewScale: CGFloat = 2,
                cornerRadius: CGFloat = 8, spacing: CGFloat = 8) {
        self.previewSize = previewSize
        self.previewScale = previewScale
        self.cornerRadius = cornerRadius
        self.spacing = spacing
    }
}

/// One parameter: its name, a slider and the value with two decimals.
public struct EffectParameterSlider: View {
    private let parameter: EffectParameter
    @Binding private var value: Float
    private let spacing: CGFloat

    public init(parameter: EffectParameter, value: Binding<Float>, spacing: CGFloat = 8) {
        self.parameter = parameter
        _value = value
        self.spacing = spacing
    }

    public var body: some View {
        LabeledContent {
            HStack(spacing: spacing) {
                Slider(value: $value, in: parameter.range) { Text(verbatim: parameter.name.inAppLanguage) }
                    .labelsHidden()
                    .accessibilityValue(Text(verbatim: Self.format(value)))
                ZStack(alignment: .trailing) {
                    // The widest value it can show, so the slider doesn't move as the digits change.
                    Text(verbatim: Self.format(parameter.range.upperBound + 0.88)).hidden()
                    Text(verbatim: Self.format(value))
                }
                .monospacedDigit()
                .accessibilityHidden(true)
            }
        } label: {
            Text(verbatim: parameter.name.inAppLanguage)
        }
    }

    static func format(_ value: Float) -> String {
        Double(value).formatted(.number.precision(.fractionLength(2)).locale(.init(identifier: Bundle.main.preferredLocalizations.first ?? "en")))
    }
}

/// The effect drawn on ShaderKit's test scene, off the main actor: while a slider moves, only the
/// latest value is drawn.
public struct EffectPreview: View {
    private let effect: Effect
    private let values: [String: Float]
    private let style: EffectSettingsStyle
    @State private var image: CGImage?
    @State private var failure: String?
    /// Keeps another preview on screen from overtaking this one's requests.
    @State private var id = UUID()

    private static let renderer = Result { try EffectPreviewRenderer() }
    private static let scene = TestPicture.scene()

    /// `values` by parameter id (`EffectValues.values(for:in:)`); missing ones take their default.
    public init(effect: Effect, values: [String: Float], style: EffectSettingsStyle = .init()) {
        self.effect = effect
        self.values = values
        self.style = style
    }

    public var body: some View {
        HStack {
            Spacer()
            Group {
                if let image {
                    Image(decorative: image, scale: style.previewScale)
                        .resizable()
                        .interpolation(.none)
                } else {
                    Color.black
                }
            }
            .frame(width: style.previewSize.width, height: style.previewSize.height)
            .clipShape(.rect(cornerRadius: style.cornerRadius))
            .overlay {
                if let failure {
                    Text(verbatim: failure).font(.caption).foregroundStyle(.white).padding(style.spacing)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Preview of the effect", bundle: .module))
            Spacer()
        }
        .task(id: PreviewKey(effect: effect, values: values, size: style.previewSize, scale: style.previewScale)) { await render() }
    }

    struct PreviewKey: Hashable {
        let effect: Effect
        let values: [String: Float]
        let size: CGSize
        let scale: CGFloat
    }

    private func render() async {
        guard case .success(let renderer) = Self.renderer else {
            failure = String(localized: "This device can't draw the preview.", bundle: .module)
            return
        }
        let width = Int(style.previewSize.width * style.previewScale), height = Int(style.previewSize.height * style.previewScale)
        do {
            // nil: a newer value came in; its own task shows it.
            guard let drawn = try await renderer.render(effect, values: effect.values(values), picture: Self.scene,
                                                        width: width, height: height, preview: id) else { return }
            image = drawn
            failure = nil
        } catch {
            image = nil
            failure = String(describing: error)
        }
    }
}

enum ShaderKitUIBundle {
    static var bundle: Bundle { .module }
}

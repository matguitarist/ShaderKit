import CoreGraphics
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

    /// Sets one value, clamped to the parameter's range. Non-finite values (`NaN`, `±inf`) are ignored.
    public static func set(_ value: Float, for parameter: EffectParameter, of effect: Effect, in values: inout [String: Float]) {
        guard value.isFinite else { return }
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
/// ShaderKit's test scene (or a custom screenshot), the effect's summary, a slider per parameter and
/// Restore Defaults. The app keeps the choice where it likes (GBALauncherKit's `EffectSettings` in
/// effect.ini) and adds its own footer, `.disabled` while the game runs, and saving on change.
///
///     EffectSettingsSection(effectID: $settings.effectID, values: $settings.values) {
///         Text("An effect replaces Display › Scaling.")
///     }
public struct EffectSettingsSection<Footer: View>: View {
    @Environment(\.locale) private var locale
    @Environment(\.effectSettingsStyle) private var environmentStyle
    @Binding private var effectID: String?
    @Binding private var values: [String: Float]
    private let effects: [Effect]
    private let styleOverride: EffectSettingsStyle?
    private let previewImage: CGImage?
    private let showsComparison: Bool
    private let footer: Footer

    /// - Parameters:
    ///   - effectID: the chosen effect's id; nil for none.
    ///   - values: every effect's values, keyed "<effect>.<parameter>" (see `EffectValues`).
    ///   - effects: the effects the picker offers, in order.
    ///   - style: sizes and spacing, overriding `.effectSettingsStyle(...)` when given.
    ///   - previewImage: optional custom picture to preview on instead of `TestPicture.scene()`.
    ///   - showsComparison: when true, shows a toggle button to switch between the effect and the original picture.
    public init(effectID: Binding<String?>, values: Binding<[String: Float]>, effects: [Effect] = EffectCatalog.all,
                style: EffectSettingsStyle? = nil, previewImage: CGImage? = nil, showsComparison: Bool = false,
                @ViewBuilder footer: () -> Footer) {
        _effectID = effectID
        _values = values
        self.effects = effects
        self.styleOverride = style
        self.previewImage = previewImage
        self.showsComparison = showsComparison
        self.footer = footer()
    }

    private var resolvedStyle: EffectSettingsStyle { styleOverride ?? environmentStyle }
    private var effect: Effect? { effectID.flatMap { id in effects.first { $0.id == id } } }

    public var body: some View {
        Section {
            Picker(selection: $effectID) {
                Text("None", bundle: .module).tag(String?.none)
                ForEach(effects) { effect in
                    Text(verbatim: effect.name.inLanguage(locale)).tag(Optional(effect.id))
                }
            } label: {
                Text("Effect", bundle: .module)
            }
            if let effect {
                EffectPreview(effect: effect, values: EffectValues.values(for: effect, in: values),
                              style: resolvedStyle, previewImage: previewImage, showsComparison: showsComparison)
                Text(verbatim: effect.summary.inLanguage(locale))
                    .foregroundStyle(.secondary)
                ForEach(effect.parameters) { parameter in
                    EffectParameterSlider(parameter: parameter, value: binding(parameter, of: effect),
                                          spacing: resolvedStyle.spacing)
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
         style: EffectSettingsStyle? = nil, previewImage: CGImage? = nil, showsComparison: Bool = false) {
        self.init(effectID: effectID, values: values, effects: effects, style: style,
                  previewImage: previewImage, showsComparison: showsComparison) { EmptyView() }
    }
}

/// The sizes the effect views use; the defaults match the GBA launchers' tokens (Space.sm, Radius.control).
public struct EffectSettingsStyle: Sendable, Equatable, Hashable {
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

private struct EffectSettingsStyleKey: EnvironmentKey {
    static let defaultValue = EffectSettingsStyle()
}

public extension EnvironmentValues {
    /// Default sizes and spacing used by `EffectSettingsSection`, `EffectPreview` and `EffectParameterSlider`.
    var effectSettingsStyle: EffectSettingsStyle {
        get { self[EffectSettingsStyleKey.self] }
        set { self[EffectSettingsStyleKey.self] = newValue }
    }
}

public extension View {
    /// Sets the `EffectSettingsStyle` for ShaderKitUI views within this hierarchy.
    func effectSettingsStyle(_ style: EffectSettingsStyle) -> some View {
        environment(\.effectSettingsStyle, style)
    }
}

/// One parameter: its name, a slider and the value with two decimals.
public struct EffectParameterSlider: View {
    @Environment(\.locale) private var locale
    @Environment(\.effectSettingsStyle) private var environmentStyle
    private let parameter: EffectParameter
    @Binding private var value: Float
    private let spacingOverride: CGFloat?

    public init(parameter: EffectParameter, value: Binding<Float>, spacing: CGFloat? = nil) {
        self.parameter = parameter
        _value = value
        self.spacingOverride = spacing
    }

    private var resolvedSpacing: CGFloat { spacingOverride ?? environmentStyle.spacing }

    public var body: some View {
        LabeledContent {
            HStack(spacing: resolvedSpacing) {
                Slider(value: $value, in: parameter.range) { Text(verbatim: parameter.name.inLanguage(locale)) }
                    .labelsHidden()
                    .accessibilityValue(Text(verbatim: Self.format(value, locale: locale)))
                ZStack(alignment: .trailing) {
                    // Both endpoints hidden so neither a minus sign nor an extra digit moves the slider.
                    ForEach(Self.sizingPlaceholders(for: parameter.range, locale: locale), id: \.self) { placeholder in
                        Text(verbatim: placeholder).hidden()
                    }
                    Text(verbatim: Self.format(value, locale: locale))
                }
                .monospacedDigit()
                .accessibilityHidden(true)
            }
        } label: {
            Text(verbatim: parameter.name.inLanguage(locale))
        }
    }

    nonisolated static func format(_ value: Float) -> String {
        format(value, locale: Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"))
    }

    nonisolated static func format(_ value: Float, locale: Locale) -> String {
        Double(value).formatted(.number.precision(.fractionLength(2)).locale(locale))
    }

    /// Hidden sizing candidates derived from both range endpoints so negative ranges don't jitter.
    nonisolated static func sizingPlaceholders(for range: ClosedRange<Float>, locale: Locale) -> [String] {
        let lowValue = range.lowerBound < 0 ? min(range.lowerBound, -0.01) : range.lowerBound
        let low = widenDigits(format(lowValue, locale: locale))
        let high = widenDigits(format(range.upperBound, locale: locale))
        return low == high ? [high] : [low, high]
    }

    /// The widest formatted endpoint placeholder for `range` in `locale`.
    nonisolated static func sizingPlaceholder(for range: ClosedRange<Float>, locale: Locale) -> String {
        let candidates = sizingPlaceholders(for: range, locale: locale)
        return candidates.max { $0.count < $1.count } ?? candidates[0]
    }

    private nonisolated static func widenDigits(_ text: String) -> String {
        String(text.map { $0.isASCII && $0.isNumber ? "8" : $0 })
    }
}

/// The effect drawn on ShaderKit's test scene (or a custom picture), off the main actor: while a
/// slider moves, only the latest value is drawn. Press and hold the preview to compare with the
/// original picture, or pass `showsComparison: true` for a persistent toggle button.
public struct EffectPreview: View {
    @Environment(\.locale) private var locale
    @Environment(\.effectSettingsStyle) private var environmentStyle
    private let effect: Effect
    private let values: [String: Float]
    private let styleOverride: EffectSettingsStyle?
    private let previewImage: CGImage?
    private let showsComparison: Bool
    @State private var image: CGImage?
    @State private var failure: PreviewFailure?
    @State private var isHoldingOriginal = false
    @State private var showingOriginalToggle = false
    /// Keeps another preview on screen from overtaking this one's requests.
    @State private var id = UUID()

    private static let renderer = Result { try EffectPreviewRenderer() }
    private static let scene = TestPicture.scene()

    enum PreviewFailure: Equatable {
        case noDevice
        case renderer(EffectRenderer.Failure)
        case other(String)
    }

    /// `values` by parameter id (`EffectValues.values(for:in:)`); missing ones take their default.
    public init(effect: Effect, values: [String: Float], style: EffectSettingsStyle? = nil,
                previewImage: CGImage? = nil, showsComparison: Bool = false) {
        self.effect = effect
        self.values = values
        self.styleOverride = style
        self.previewImage = previewImage
        self.showsComparison = showsComparison
    }

    private var resolvedStyle: EffectSettingsStyle { styleOverride ?? environmentStyle }
    private var sourceImage: CGImage { previewImage ?? Self.scene }
    private var showingOriginal: Bool { isHoldingOriginal || (showsComparison && showingOriginalToggle) }

    public var body: some View {
        let style = resolvedStyle
        let displayed = showingOriginal ? sourceImage : image
        HStack {
            Spacer()
            Group {
                if let displayed {
                    Image(decorative: displayed, scale: style.previewScale)
                        .resizable()
                        .interpolation(.none)
                } else {
                    Color.black
                }
            }
            .frame(width: style.previewSize.width, height: style.previewSize.height)
            .clipShape(.rect(cornerRadius: style.cornerRadius))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if failure == nil, image != nil { isHoldingOriginal = true }
                    }
                    .onEnded { _ in
                        isHoldingOriginal = false
                    }
            )
            .overlay(alignment: .topLeading) {
                if showingOriginal, failure == nil {
                    Text("Original picture", bundle: .module)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(style.spacing)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showsComparison, failure == nil {
                    Button {
                        showingOriginalToggle.toggle()
                    } label: {
                        Group {
                            if showingOriginalToggle {
                                Text("Show Effect", bundle: .module)
                            } else {
                                Text("Show Original", bundle: .module)
                            }
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(style.spacing)
                }
            }
            .overlay {
                if let failure {
                    Text(verbatim: Self.failureMessage(for: failure, locale: locale))
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(style.spacing)
                }
            }
            .accessibilityElement(children: showsComparison ? .contain : .ignore)
            .accessibilityLabel(Text("Preview of the effect", bundle: .module))
            .accessibilityHint(Text("Press and hold to compare with the original picture.", bundle: .module))
            Spacer()
        }
        .task(id: PreviewKey(effect: effect, values: values, size: style.previewSize, scale: style.previewScale,
                             previewImage: previewImage)) {
            await render()
        }
    }

    struct PreviewKey: Hashable {
        let effect: Effect
        let values: [String: Float]
        let size: CGSize
        let scale: CGFloat
        let imageID: ObjectIdentifier?
        let imageWidth: Int
        let imageHeight: Int

        init(effect: Effect, values: [String: Float], size: CGSize, scale: CGFloat, previewImage: CGImage? = nil) {
            self.effect = effect
            self.values = values
            self.size = size
            self.scale = scale
            self.imageID = previewImage.map(ObjectIdentifier.init)
            self.imageWidth = previewImage?.width ?? 0
            self.imageHeight = previewImage?.height ?? 0
        }
    }

    nonisolated static func failureMessage(for failure: PreviewFailure, locale: Locale) -> String {
        switch failure {
        case .noDevice:
            let localized = String(localized: "This device can't draw the preview.", bundle: .module, locale: locale)
            if locale.language.languageCode == .french, localized == "This device can't draw the preview." {
                return "Cet appareil ne peut pas afficher l’aperçu."
            }
            return localized
        case .renderer(let error):
            let localized: String = switch error {
            case .noMetal:
                String(localized: "This device has no Metal GPU.", bundle: .module, locale: locale)
            case .compile(let effect, let message):
                String(format: String(localized: "The effect %@ doesn't compile: %@", bundle: .module, locale: locale),
                       locale: locale, effect, message)
            case .render(let message):
                String(format: String(localized: "The effect couldn't draw: %@", bundle: .module, locale: locale),
                       locale: locale, message)
            }
            if locale.language.languageCode == .french, localized == error.description {
                return error.localizedDescription(for: locale)
            }
            return localized
        case .other(let message):
            return message
        }
    }

    private func render() async {
        guard case .success(let renderer) = Self.renderer else {
            failure = .noDevice
            return
        }
        let style = resolvedStyle
        let width = Int(style.previewSize.width * style.previewScale)
        let height = Int(style.previewSize.height * style.previewScale)
        do {
            // nil: a newer value came in; its own task shows it.
            guard let drawn = try await renderer.render(effect, values: effect.values(values), picture: sourceImage,
                                                        width: width, height: height, preview: id) else { return }
            image = drawn
            failure = nil
        } catch let error as EffectRenderer.Failure {
            image = nil
            failure = .renderer(error)
        } catch {
            image = nil
            failure = .other(error.localizedDescription)
        }
    }
}

enum ShaderKitUIBundle {
    static var bundle: Bundle { .module }
}

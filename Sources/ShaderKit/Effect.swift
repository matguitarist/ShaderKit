import Foundation

/// Text in English, with French when the effect has it.
public struct EffectText: Sendable, Hashable {
    public let english: String
    public let french: String?

    public init(english: String, french: String? = nil) {
        self.english = english
        self.french = french
    }

    /// The French text when `locale` is French, else the English. `Locale.current` follows the Mac's
    /// region settings, which can differ from the language the app's own text is in: a settings screen
    /// wants `inAppLanguage` (or `resolved(for: .app)` with AppShellKit).
    public func resolved(for locale: Locale = .current) -> String {
        if locale.language.languageCode == .french, let french { return french }
        return english
    }

    /// The text in `locale`'s language (French when `locale` is French, else English).
    /// Use this in SwiftUI views with `@Environment(\.locale)` so dynamic locale overrides apply.
    public func inLanguage(_ locale: Locale) -> String { resolved(for: locale) }

    /// The text in the language the app's own text is in (its main bundle's first localization),
    /// so it matches the words around it even when the Mac runs in another language.
    public var inAppLanguage: String { resolved(in: .main) }

    /// The text in the language `bundle` shows (its first preferred localization).
    public func resolved(in bundle: Bundle) -> String { resolved(preferring: bundle.preferredLocalizations) }

    /// The text in the first of `languages` ("fr-CA", "en"): French when it is French, else English.
    public func resolved(preferring languages: [String]) -> String {
        resolved(for: Locale(identifier: languages.first ?? "en"))
    }
}

/// One adjustable value of an effect, a slider in a settings screen.
public struct EffectParameter: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: EffectText
    public let range: ClosedRange<Float>
    public let defaultValue: Float
}

/// A picture effect: Metal Shading Language source with a header that names it and its parameters.
///
/// The header is comment lines at the top of the file:
///
///     // @name Handheld LCD | Écran de console portable
///     // @summary What it looks like. | À quoi il ressemble.
///     // @credit Written for ShaderKit (MIT)
///     // @param grid 0 1 0.5 | Grid | Grille        (id, lowest, highest, default, names)
///
/// The source defines `sk_fragment` against the prelude's contract (`SKUniforms`, `SKVertex`).
public struct Effect: Identifiable, Sendable, Hashable {
    public let id: String
    public let name: EffectText
    public let summary: EffectText
    public let credit: String
    /// At most eight, in the order the shader reads them from `SKUniforms.params`.
    public let parameters: [EffectParameter]
    /// The effect's own source, without the prelude.
    public let source: String

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case missing(String)
        case badParameter(String)
        case tooManyParameters
        /// Two @param lines with one id: they'd share one value.
        case duplicateParameter(String)

        public var description: String {
            switch self {
            case .missing(let tag): "The effect has no @\(tag) line."
            case .badParameter(let line): "Can't read the parameter line: \(line)"
            case .tooManyParameters: "An effect has at most eight parameters."
            case .duplicateParameter(let id): "Two parameters are named \(id)."
            }
        }
    }

    public init(id: String, source: String) throws {
        var name: EffectText?
        var summary: EffectText?
        var credit = ""
        var parameters: [EffectParameter] = []
        for raw in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            // "// @tag", with spaces or tabs between the slashes and the @.
            let comment = line.hasPrefix("//") ? line.dropFirst(2).drop(while: \.isWhitespace) : nil
            guard let comment, comment.hasPrefix("@") else {
                if line.isEmpty || line.hasPrefix("//") { continue } else { break }
            }
            let body = comment.dropFirst()
            let tag = body.prefix { !$0.isWhitespace }
            let rest = body.dropFirst(tag.count).trimmingCharacters(in: .whitespacesAndNewlines)
            switch tag {
            case "name": name = Self.text(rest) ?? name
            case "summary": summary = Self.text(rest) ?? summary
            case "credit": credit = rest
            case "param":
                let parts = rest.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                let numbers = parts.first?.split(whereSeparator: \.isWhitespace) ?? []
                guard parts.count >= 2, !parts[1].isEmpty, numbers.count == 4,
                      let low = Float(numbers[1]), let high = Float(numbers[2]), let value = Float(numbers[3]),
                      low.isFinite, high.isFinite, value.isFinite,
                      low < high, (low...high).contains(value)
                else { throw ParseError.badParameter(line) }
                guard !parameters.contains(where: { $0.id == numbers[0] }) else {
                    throw ParseError.duplicateParameter(String(numbers[0]))
                }
                let english = parts[1]
                let french = parts.count > 2 && !parts[2].isEmpty ? parts[2] : nil
                parameters.append(EffectParameter(id: String(numbers[0]), name: EffectText(english: english, french: french),
                                                  range: low...high, defaultValue: value))
            default: continue
            }
        }
        guard let name else { throw ParseError.missing("name") }
        guard let summary else { throw ParseError.missing("summary") }
        guard parameters.count <= 8 else { throw ParseError.tooManyParameters }
        self.id = id
        self.name = name
        self.summary = summary
        self.credit = credit
        self.parameters = parameters
        self.source = source
    }

    /// "English | Français"; nil when there is no English, so an empty line reads as missing.
    private static func text(_ value: String) -> EffectText? {
        let parts = value.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let english = parts.first, !english.isEmpty else { return nil }
        let french = parts.count > 1 && !parts[1].isEmpty ? parts[1] : nil
        return EffectText(english: english, french: french)
    }

    /// What a host compiles: the prelude, then the effect.
    public var program: String { EffectCatalog.prelude + "\n" + source }

    /// The values in the shader's order: the ones given (clamped to their range), defaults for the rest.
    public func values(_ chosen: [String: Float] = [:]) -> [Float] {
        parameters.map { p in
            guard let v = chosen[p.id], v.isFinite else { return p.defaultValue }
            return min(max(v, p.range.lowerBound), p.range.upperBound)
        }
    }

    /// The values as one line, "0.5,1,0.35", for hosts that read them from text.
    public func valueList(_ chosen: [String: Float] = [:]) -> String {
        values(chosen).map { String(format: "%g", Double($0)) }.joined(separator: ",")
    }

    /// Writes the program to `folder/<id>.metal` and returns its URL.
    @discardableResult
    public func writeProgram(into folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(id).metal")
        try Data(program.utf8).write(to: url, options: .atomic)
        return url
    }
}

/// The effects that come with ShaderKit.
public enum EffectCatalog {
    /// The contract every effect's source follows; hosts compile it in front of the effect.
    public static let prelude: String = {
        guard let folder else { return "" }
        return (try? String(contentsOf: folder.appending(path: "Prelude.metal"), encoding: .utf8)) ?? ""
    }()

    /// An effect file that couldn't be read or whose header doesn't parse.
    public struct LoadError: Error, Equatable, CustomStringConvertible {
        /// The file's name ("crt-tv.metal").
        public let file: String
        public let message: String

        public init(file: String, message: String) {
            self.file = file
            self.message = message
        }

        public var description: String { "\(file): \(message)" }
    }

    /// In the order a picker shows them. An effect that doesn't load is left out and listed in
    /// `failures`; `loadAll()` throws instead.
    public static var all: [Effect] { bundled.effects }

    /// The bundled effects `all` left out, with why; empty when every one loads.
    public static var failures: [LoadError] { bundled.failures }

    /// Every bundled effect in picker order, throwing on the first that doesn't load.
    public static func loadAll() throws -> [Effect] {
        guard let folder else {
            throw LoadError(file: "Effects", message: "Bundled effects folder is missing.")
        }
        return try loadAll(from: folder)
    }

    /// Every effect in `folder` (its `.metal` files but the prelude), throwing on the first that doesn't load.
    public static func loadAll(from folder: URL) throws -> [Effect] {
        let (effects, failures) = loadEach(from: folder)
        if let failure = failures.first { throw failure }
        return effects
    }

    /// The effects in `folder` that load, in picker order, and the files that don't.
    public static func loadEach(from folder: URL) -> (effects: [Effect], failures: [LoadError]) {
        let order = ["lcd-grid", "handheld-colors", "crt-arcade", "crt-tv", "rounded-pixels"]
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension.lowercased() == "metal" && $0.lastPathComponent != "Prelude.metal" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            return ([], [LoadError(file: folder.lastPathComponent, message: error.localizedDescription)])
        }
        var effects: [Effect] = []
        var failures: [LoadError] = []
        for url in files {
            do {
                let source = try String(contentsOf: url, encoding: .utf8)
                effects.append(try Effect(id: url.deletingPathExtension().lastPathComponent, source: source))
            } catch let error as Effect.ParseError {
                failures.append(LoadError(file: url.lastPathComponent, message: error.description))
            } catch {
                failures.append(LoadError(file: url.lastPathComponent, message: error.localizedDescription))
            }
        }
        effects.sort { (order.firstIndex(of: $0.id) ?? order.count, $0.id) < (order.firstIndex(of: $1.id) ?? order.count, $1.id) }
        return (effects, failures)
    }

    /// Built-in effects merged with custom `.metal` effects from `customFolder`.
    /// Built-in effects keep their picker order; a custom effect with the same id replaces the
    /// built-in one in place, and new custom effects follow in alphabetical order by id.
    /// If `customFolder` does not exist, returns the built-in effects with no extra failures.
    public static func loadMerged(including customFolder: URL) -> (effects: [Effect], failures: [LoadError]) {
        guard FileManager.default.fileExists(atPath: customFolder.path) else {
            return (bundled.effects, bundled.failures)
        }
        let custom = loadEach(from: customFolder)
        return (merge(builtIn: bundled.effects, custom: custom.effects), bundled.failures + custom.failures)
    }

    /// Merges `builtIn` and `custom` effects: a custom effect with the same id replaces the
    /// built-in one in place, and additional custom effects are appended sorted by id.
    public static func merge(builtIn: [Effect] = all, custom: [Effect]) -> [Effect] {
        var result = builtIn
        var indexByID: [String: Int] = [:]
        for (idx, effect) in result.enumerated() {
            indexByID[effect.id] = idx
        }
        var extrasByID: [String: Effect] = [:]
        for effect in custom {
            if let idx = indexByID[effect.id] {
                result[idx] = effect
            } else {
                extrasByID[effect.id] = effect
            }
        }
        let extras = extrasByID.values.sorted { $0.id < $1.id }
        return result + extras
    }

    private static let bundled: (effects: [Effect], failures: [LoadError]) = {
        guard let folder else {
            return ([], [LoadError(file: "Effects", message: "Bundled effects folder is missing.")])
        }
        return loadEach(from: folder)
    }()

    public static func effect(id: String) -> Effect? { all.first { $0.id == id } }

    static var folder: URL? {
        Bundle.module.url(forResource: "Effects", withExtension: nil)
            ?? Bundle.module.resourceURL?.appending(path: "Effects")
    }
}

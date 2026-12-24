import CoreGraphics
import Foundation
import ImageIO
import Metal
import Testing
@testable import ShaderKit

struct CatalogTests {
    @Test func catalogHasEveryEffectInOrder() {
        #expect(EffectCatalog.all.map(\.id) == ["lcd-grid", "handheld-colors", "crt-arcade", "crt-tv", "rounded-pixels"])
        #expect(EffectCatalog.prelude.contains("struct SKUniforms"))
    }

    @Test func everyEffectHasFrenchAndSaneParameters() {
        for effect in EffectCatalog.all {
            #expect(effect.name.french != nil, "\(effect.id)")
            #expect(effect.summary.french != nil, "\(effect.id)")
            #expect(!effect.credit.isEmpty, "\(effect.id)")
            #expect(Set(effect.parameters.map(\.id)).count == effect.parameters.count)
            for p in effect.parameters {
                #expect(p.range.contains(p.defaultValue))
                #expect(p.name.french != nil, "\(effect.id).\(p.id)")
            }
        }
    }

    @Test func everyBundledEffectParses() throws {
        let folder = try #require(EffectCatalog.folder)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "metal" && $0.lastPathComponent != "Prelude.metal" }
        let loaded = try EffectCatalog.loadAll()
        #expect(loaded.count == files.count)
        #expect(loaded == EffectCatalog.all)
        #expect(EffectCatalog.failures.isEmpty, "\(EffectCatalog.failures)")
    }

    @Test func aBrokenEffectIsReportedNotDroppedSilently() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ShaderKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("// @name Good\n// @summary s\n".utf8).write(to: folder.appending(path: "good.metal"))
        try Data("// @summary no name\n".utf8).write(to: folder.appending(path: "broken.metal"))
        #expect(throws: EffectCatalog.LoadError(file: "broken.metal", message: Effect.ParseError.missing("name").description)) {
            try EffectCatalog.loadAll(from: folder)
        }
        let (effects, failures) = EffectCatalog.loadEach(from: folder)
        #expect(effects.map(\.id) == ["good"])
        #expect(failures.map(\.file) == ["broken.metal"])
    }

    @Test func valuesAreClampedAndOrdered() throws {
        let effect = try #require(EffectCatalog.effect(id: "lcd-grid"))
        #expect(effect.values(["brightness": 9, "grid": 0.25]) == [0.25, 0.35, 1.6])
        #expect(effect.valueList() == "0.5,0.35,1.15")
        #expect(effect.values(["grid": .nan]) == [0.5, 0.35, 1.15])
    }

    @Test func headerErrors() {
        #expect(throws: Effect.ParseError.missing("name")) { try Effect(id: "x", source: "// @summary s\n") }
        #expect(throws: Effect.ParseError.badParameter("// @param a 0 1 2 | A")) {
            try Effect(id: "x", source: "// @name n\n// @summary s\n// @param a 0 1 2 | A\n")
        }
    }

    @Test func anEmptyNameOrSummaryLineIsMissingNotACrash() {
        #expect(throws: Effect.ParseError.missing("name")) { try Effect(id: "x", source: "// @name\n// @summary s\n") }
        #expect(throws: Effect.ParseError.missing("name")) { try Effect(id: "x", source: "// @name   | Nom\n// @summary s\n") }
        #expect(throws: Effect.ParseError.missing("summary")) { try Effect(id: "x", source: "// @name n\n// @summary \n") }
        #expect((try? Effect(id: "x", source: "// @name n |\n// @summary s\n"))?.name == EffectText(english: "n"))
    }

    @Test func aDuplicateParameterIdIsRejected() {
        // Two sliders with one id would share one value and the second would never reach the shader.
        #expect(throws: Effect.ParseError.duplicateParameter("a")) {
            try Effect(id: "x", source: "// @name n\n// @summary s\n// @param a 0 1 0.5 | A\n// @param a 0 2 1 | A again\n")
        }
    }

    @Test func aParameterLineWithTabsReads() throws {
        let effect = try Effect(id: "x", source: "// @name n\n// @summary s\n//\t@param\tgrid\t0\t1\t0.5\t|\tGrid\t|\tGrille\n"
            + "// @param  glow   0  2   1 | Glow\n")
        #expect(effect.parameters.map(\.id) == ["grid", "glow"])
        #expect(effect.parameters.first?.range == 0...1)
        #expect(effect.parameters.first?.name == EffectText(english: "Grid", french: "Grille"))
        #expect(effect.parameters.last?.defaultValue == 1)
    }

    @Test func textFollowsTheAppsLanguageNotOnlyTheMacs() {
        let text = EffectText(english: "Grid", french: "Grille")
        #expect(text.resolved(preferring: ["fr-CA", "en"]) == "Grille")
        #expect(text.resolved(preferring: ["en", "fr"]) == "Grid")
        #expect(text.resolved(preferring: []) == "Grid")
        #expect(EffectText(english: "Grid").resolved(preferring: ["fr"]) == "Grid")
        #expect(text.resolved(in: .main) == text.resolved(preferring: Bundle.main.preferredLocalizations))
        #expect(text.inAppLanguage == text.resolved(in: .main))
        #expect(text.resolved(for: Locale(identifier: "fr_FR")) == "Grille")
        #expect(text.inLanguage(Locale(identifier: "fr")) == "Grille")
        #expect(text.inLanguage(Locale(identifier: "en")) == "Grid")
        #expect(EffectText(english: "Grid").inLanguage(Locale(identifier: "fr")) == "Grid")
    }

    @Test func crlfHeaderParsesCleanlyWithoutCarriageReturns() throws {
        let source = [
            "// @name Windows CRT | Écran cathodique",
            "// @summary Soft lines. | Lignes douces.",
            "// @credit ShaderKit (MIT)",
            "// @param gain -1.5 1.5 0.25 | Gain | Niveau",
            "fragment float4 sk_fragment(SKVertex in [[stage_in]]) { return float4(1.0); }",
            ""
        ].joined(separator: "\r\n")
        let effect = try Effect(id: "win-crt", source: source)
        #expect(effect.name == EffectText(english: "Windows CRT", french: "Écran cathodique"))
        #expect(effect.summary == EffectText(english: "Soft lines.", french: "Lignes douces."))
        #expect(effect.credit == "ShaderKit (MIT)")
        #expect(!effect.credit.contains("\r"))
        #expect(effect.parameters.count == 1)
        let param = try #require(effect.parameters.first)
        #expect(param.id == "gain")
        #expect(param.range == -1.5...1.5)
        #expect(param.defaultValue == 0.25)
        #expect(param.name == EffectText(english: "Gain", french: "Niveau"))
        #expect(!(param.name.french?.contains("\r") ?? false))

        let folder = FileManager.default.temporaryDirectory.appending(path: "ShaderKitCRLF-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(source.utf8).write(to: folder.appending(path: "win-crt.metal"))
        let (loaded, failures) = EffectCatalog.loadEach(from: folder)
        #expect(failures.isEmpty)
        #expect(loaded == [effect])
    }

    @Test func nonFiniteParametersAreRejected() {
        let cases = [
            "// @param a nan 1 0.5 | A",
            "// @param a 0 nan 0.5 | A",
            "// @param a 0 1 nan | A",
            "// @param a -inf 1 0 | A",
            "// @param a 0 inf 0.5 | A",
            "// @param a -inf inf 0 | A",
            "// @param a 0 1 0.5 |   ",
        ]
        for line in cases {
            #expect(throws: Effect.ParseError.badParameter(line.trimmingCharacters(in: .whitespacesAndNewlines))) {
                try Effect(id: "x", source: "// @name N\n// @summary S\n\(line)\n")
            }
        }
    }

    @Test func customShaderFolderMergesWithBuiltInEffects() throws {
        let missingFolder = FileManager.default.temporaryDirectory.appending(path: "ShaderKitMissing-\(UUID().uuidString)")
        let missingResult = EffectCatalog.loadMerged(including: missingFolder)
        #expect(missingResult.effects == EffectCatalog.all)
        #expect(missingResult.failures.isEmpty)

        let folder = FileManager.default.temporaryDirectory.appending(path: "ShaderKitCustom-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("// @name Custom LCD | LCD perso\r\n// @summary Override. | Remplacement.\r\n".utf8)
            .write(to: folder.appending(path: "lcd-grid.metal"))
        try Data("// @name Sepia | Sépia\r\n// @summary Warm tone. | Teinte chaude.\r\n".utf8)
            .write(to: folder.appending(path: "sepia.metal"))
        try Data("// @name Amber | Ambre\n// @summary Retro monitor. | Moniteur rétro.\n".utf8)
            .write(to: folder.appending(path: "amber.metal"))

        let merged = EffectCatalog.loadMerged(including: folder)
        #expect(merged.failures.isEmpty)
        #expect(merged.effects.map(\.id) == ["lcd-grid", "handheld-colors", "crt-arcade", "crt-tv", "rounded-pixels", "amber", "sepia"])
        #expect(merged.effects.first?.name.english == "Custom LCD")
        #expect(merged.effects.first?.name.french == "LCD perso")
    }

    @Test func testPictureHandlesTinyAndInvalidDimensionsSafely() {
        let oneByOne = TestPicture.scene(width: 1, height: 1)
        #expect(oneByOne.width == 1 && oneByOne.height == 1)
        let twoByTwo = TestPicture.scene(width: 2, height: 2)
        #expect(twoByTwo.width == 2 && twoByTwo.height == 2)
        let clampedZero = TestPicture.scene(width: 0, height: -4)
        #expect(clampedZero.width == 1 && clampedZero.height == 1)
    }

    @Test func programIsPreludeThenEffect() throws {
        let effect = try #require(EffectCatalog.all.first)
        #expect(effect.program.hasPrefix(EffectCatalog.prelude))
        let folder = FileManager.default.temporaryDirectory.appending(path: "ShaderKitTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try effect.writeProgram(into: folder)
        #expect(try String(contentsOf: url, encoding: .utf8) == effect.program)
    }
}

/// What needs no GPU, so it runs everywhere.
struct RendererContractTests {
    @Test func noMetalDoesntSayMacOnIOS() {
        let text = EffectRenderer.Failure.noMetal.description
        #expect(!text.contains("Mac"))
        #expect(text.contains("Metal"))
    }

    @Test func failureDescriptionsLocalizeInEnglishAndFrench() {
        let en = Locale(identifier: "en")
        let fr = Locale(identifier: "fr")
        #expect(EffectRenderer.Failure.noMetal.localizedDescription(for: en) == "This device has no Metal GPU.")
        let frNoMetal = EffectRenderer.Failure.noMetal.localizedDescription(for: fr)
        #expect(frNoMetal.contains("Metal") && !frNoMetal.contains("Mac") && frNoMetal != EffectRenderer.Failure.noMetal.description)

        let compile = EffectRenderer.Failure.compile(effect: "crt-tv", message: "syntax error")
        #expect(compile.localizedDescription(for: en) == "The effect crt-tv doesn't compile: syntax error")
        #expect(compile.localizedDescription(for: fr) == "L’effet crt-tv ne se compile pas : syntax error")

        let render = EffectRenderer.Failure.render("no size")
        #expect(render.localizedDescription(for: en) == "The effect couldn't draw: no size")
        #expect(render.localizedDescription(for: fr) == "Impossible d’afficher l’effet : no size")
    }

    @Test func dimensionValidationRejectsZeroHugeAndOverflowingSizes() throws {
        let valid = try EffectRenderer.validateDimensions(width: 240, height: 160)
        #expect(valid.bytesPerRow == 960 && valid.byteCount == 153_600)

        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.validateDimensions(width: 0, height: 10)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.validateDimensions(width: 10, height: -1)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.validateDimensions(width: EffectRenderer.maxTextureDimension + 1, height: 16)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.validateDimensions(width: Int.max, height: Int.max, maxDimension: .max)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.validateDimensions(width: Int.max / 2, height: 4, maxDimension: .max)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try EffectRenderer.image(Data(count: 4), width: 10, height: 10)
        }
    }

    @Test func pipelineLRUCacheEvictsLeastRecentlyUsed() {
        var cache = EffectRenderer.LRUCache<String, Int>(capacity: 3)
        cache.set("a", value: 1)
        cache.set("b", value: 2)
        cache.set("c", value: 3)
        #expect(cache.count == 3)
        #expect(cache.get("a") == 1)  // "a" becomes most recently used; "b" is now LRU
        cache.set("d", value: 4)
        #expect(cache.count == 3)
        #expect(cache.get("b") == nil)
        #expect(cache.get("a") == 1)
        #expect(cache.get("c") == 3)
        #expect(cache.get("d") == 4)
    }

    @Test func uniformsMatchThePrelude() {
        #expect(MemoryLayout<EffectRenderer.Uniforms>.size == 56)
    }
}

private var canDraw: Bool {
    MTLCreateSystemDefaultDevice() != nil && ProcessInfo.processInfo.environment["SHADERKIT_SKIP_RENDERER"] == nil
}

/// Drawing needs a Metal device: skipped where there is none (some CI machines), or when
/// SHADERKIT_SKIP_RENDERER is set to check that skip.
@Suite(.enabled(if: canDraw, "no Metal device"))
struct RendererTests {
    @Test(arguments: EffectCatalog.all)
    func effectDrawsTheTestPicture(effect: Effect) throws {
        let renderer = try EffectRenderer()
        let picture = TestPicture.scene()
        let out = try renderer.render(effect, values: effect.values(), picture: picture, width: 960, height: 640)
        #expect(out.width == 960 && out.height == 640)
        let source = Self.meanBrightness(picture), drawn = Self.meanBrightness(out)
        // Not black, not blown out: within a sensible range of the original's brightness.
        #expect(drawn > source * 0.45 && drawn < source * 1.5, "\(effect.id): \(drawn) vs \(source)")
    }

    @Test func anEffectWhoseSourceChangedIsCompiledAgain() throws {
        func solid(_ value: String) throws -> Effect {
            try Effect(id: "solid", source: "// @name Solid\n// @summary s\n"
                + "fragment float4 sk_fragment(SKVertex in [[stage_in]]) { return float4(float3(\(value)), 1.0); }\n")
        }
        let white = try solid("1.0"), black = try solid("0.0")
        // The pipeline is cached on the whole program, never on a hash that two programs can share.
        #expect(EffectRenderer.cacheKey(for: white) == white.program)
        #expect(EffectRenderer.cacheKey(for: white) != EffectRenderer.cacheKey(for: black))
        let renderer = try EffectRenderer()
        let picture = TestPicture.scene()
        let first = try EffectRenderer.rgba(renderer.render(white, values: [], picture: picture, width: 4, height: 4)).0
        let second = try EffectRenderer.rgba(renderer.render(black, values: [], picture: picture, width: 4, height: 4)).0
        #expect(first[0] == 255 && second[0] == 0)
    }

    @Test func roundedPixelsKeepsFlatAreasAndChangesEdges() throws {
        let effect = try #require(EffectCatalog.effect(id: "rounded-pixels"))
        let renderer = try EffectRenderer()
        // A 4x4 picture with a black diagonal staircase on white.
        var px = [UInt8](repeating: 255, count: 4 * 4 * 4)
        for i in 0..<4 { for c in 0..<3 { px[(i * 4 + i) * 4 + c] = 0 } }
        let picture = try EffectRenderer.image(px, width: 4, height: 4)
        let out = try EffectRenderer.rgba(renderer.render(effect, values: effect.values(), picture: picture, width: 8, height: 8)).0
        func red(_ x: Int, _ y: Int) -> UInt8 { out[(y * 8 + x) * 4] }
        #expect(red(0, 0) == 0)          // the black pixel stays
        #expect(red(7, 0) == 255)        // a far white corner stays
        #expect(red(1, 2) == 0)          // the staircase's corner is filled in
    }

    @Test func aNewPictureIsDrawnNotTheOneBefore() throws {
        let effect = try #require(EffectCatalog.effect(id: "rounded-pixels"))
        let renderer = try EffectRenderer()
        let white = try EffectRenderer.image([UInt8](repeating: 255, count: 4 * 4 * 4), width: 4, height: 4)
        let black = try EffectRenderer.image([UInt8](repeating: 0, count: 4 * 4 * 4), width: 4, height: 4)
        let a = try EffectRenderer.rgba(renderer.render(effect, values: effect.values(), picture: white, width: 8, height: 8)).0
        let b = try EffectRenderer.rgba(renderer.render(effect, values: effect.values(), picture: black, width: 8, height: 8)).0
        let c = try EffectRenderer.rgba(renderer.render(effect, values: effect.values(), picture: white, width: 8, height: 8)).0
        #expect(a[0] == 255 && b[0] == 0 && c == a)
        // Another size after the first: drawn at the new size.
        let d = try renderer.render(effect, values: effect.values(), picture: white, width: 6, height: 2)
        #expect(d.width == 6 && d.height == 2)
    }

    @Test func previewsDrawOffTheMainActorAndKeepThePicture() async throws {
        let effect = try #require(EffectCatalog.effect(id: "crt-arcade"))
        let previews = try EffectPreviewRenderer()
        let picture = TestPicture.scene()
        for value in stride(from: Float(0), through: 1, by: 0.25) {
            let out = try await previews.render(effect, values: effect.values(["scanlines": value]), picture: picture,
                                                width: 96, height: 64)
            #expect(out?.width == 96)
        }
        #expect(await previews.sourceUploads == 1)
    }

    @Test func aNewPictureIsNeverTakenForTheOneBefore() throws {
        // Each picture is freed before the next is made, so they often share an address.
        let effect = try #require(EffectCatalog.effect(id: "handheld-colors"))
        let renderer = try EffectRenderer()
        let values = effect.values(["muting": 0, "darkness": 0, "grid": 0])
        for i in 0..<60 {
            let grey = UInt8(i * 4)
            let out = try autoreleasepool {
                let picture = try EffectRenderer.image([UInt8]((0..<16).flatMap { _ in [grey, grey, grey, 255] }), width: 4, height: 4)
                return try EffectRenderer.rgba(renderer.render(effect, values: values, picture: picture, width: 16, height: 16)).0
            }
            #expect(abs(Int(out[0]) - Int(grey)) <= 1, "picture \(i): \(out[0]) for \(grey)")
        }
    }

    @Test func aPreviewOvertakenByANewerOneIsDropped() async throws {
        let effect = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let previews = try EffectPreviewRenderer()
        let picture = TestPicture.scene()
        let old = previews.takeTicket(), new = previews.takeTicket()
        #expect(try await previews.draw(ticket: old, effect, values: effect.values(), picture: picture, width: 8, height: 8) == nil)
        #expect(try await previews.draw(ticket: new, effect, values: effect.values(), picture: picture, width: 8, height: 8) != nil)
        // A burst: the newest always draws, whatever happened to the others.
        let images = try await withThrowingTaskGroup(of: CGImage?.self) { group in
            for _ in 0..<12 {
                group.addTask { try await previews.render(effect, values: effect.values(), picture: picture, width: 8, height: 8) }
            }
            return try await group.reduce(into: [CGImage?]()) { $0.append($1) }
        }
        #expect(images.contains { $0 != nil })
    }

    /// Grey stays grey and about as bright, at every scale a window is likely to have.
    @Test(arguments: EffectCatalog.all, [2.0, 3, 3.5, 4, 5, 6, 7, 8])
    func greyKeepsItsColourAndBrightness(effect: Effect, scale: Double) throws {
        let grey = try EffectRenderer.image([UInt8](repeating: 128, count: 24 * 24 * 4), width: 24, height: 24)
        let side = Int(24 * scale)
        let out = try EffectRenderer.rgba(EffectRenderer().render(effect, values: effect.values(), picture: grey, width: side, height: side)).0
        func linear(_ byte: UInt8) -> Double { pow(Double(byte) / 255, 2.2) }
        // Whole cells in the middle, away from dark corners and curved borders.
        let middle = Int(6 * scale)..<Int(18 * scale)
        var sums = [0.0, 0.0, 0.0]
        for y in middle { for x in middle { for c in 0..<3 { sums[c] += linear(out[(y * side + x) * 4 + c]) } } }
        let means = sums.map { $0 / Double(middle.count * middle.count) / linear(128) }
        let low = try #require(means.min()), high = try #require(means.max())
        #expect(high - low < 0.03, "\(effect.id) at \(scale)x tints grey: \(means)")
        #expect(low > 0.7 && high < 1.15, "\(effect.id) at \(scale)x changes the brightness: \(means)")
    }

    /// The scene's light sky blue keeps its hue: a stripe that passed white took more blue than red.
    @Test(arguments: [3.0, 4, 5, 6, 8])
    func handheldLCDKeepsABrightColour(scale: Double) throws {
        let effect = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let colour: [UInt8] = [150, 190, 235, 255]
        let picture = try EffectRenderer.image([UInt8]((0..<576).flatMap { _ in colour }), width: 24, height: 24)
        let side = Int(24 * scale)
        let out = try EffectRenderer.rgba(EffectRenderer().render(effect, values: effect.values(), picture: picture, width: side, height: side)).0
        func linear(_ byte: UInt8) -> Double { pow(Double(byte) / 255, 2.2) }
        var ratios: [Double] = []
        for c in 0..<3 {
            var sum = 0.0
            for i in 0..<(side * side) { sum += linear(out[i * 4 + c]) }
            ratios.append(sum / Double(side * side) / linear(colour[c]))
        }
        let low = try #require(ratios.min()), high = try #require(ratios.max())
        #expect(high / low < 1.06, "\(scale)x: \(ratios)")
    }

    @Test func handheldColorsMuteWithoutTouchingBlackAndWhite() throws {
        let effect = try #require(EffectCatalog.effect(id: "handheld-colors"))
        let renderer = try EffectRenderer()
        func drawn(_ colour: [UInt8], _ chosen: [String: Float]) throws -> [UInt8] {
            let picture = try EffectRenderer.image([UInt8]((0..<16).flatMap { _ in colour + [255] }), width: 4, height: 4)
            let out = try EffectRenderer.rgba(renderer.render(effect, values: effect.values(chosen), picture: picture, width: 16, height: 16)).0
            return Array(out[((2 * 16 + 2) * 4)..<((2 * 16 + 2) * 4 + 3)])   // inside a pixel, off the grid
        }
        #expect(try drawn([255, 255, 255], [:]).allSatisfy { $0 >= 254 })
        let black = try drawn([0, 0, 0], [:])
        #expect(black == [0, 0, 0], "black: \(black)")
        let red = try drawn([255, 0, 0], ["muting": 1])
        #expect(red[0] < 240 && red[1] > 40 && red[2] > 40, "red: \(red)")
        // Everything at 0 is the picture as it was.
        let plain = try drawn([200, 90, 40], ["muting": 0, "darkness": 0, "grid": 0])
        #expect(zip(plain, [200, 90, 40]).allSatisfy { abs(Int($0) - $1) <= 1 }, "plain: \(plain)")
    }

    @Test func twoPreviewsDontOvertakeEachOther() async throws {
        let effect = try #require(EffectCatalog.effect(id: "lcd-grid"))
        let previews = try EffectPreviewRenderer()
        let picture = TestPicture.scene()
        let a = UUID(), b = UUID()
        let old = previews.takeTicket(for: a), first = previews.takeTicket(for: a), second = previews.takeTicket(for: b)
        #expect(try await previews.draw(ticket: first, preview: a, effect, values: effect.values(), picture: picture, width: 8, height: 8) != nil)
        #expect(try await previews.draw(ticket: second, preview: b, effect, values: effect.values(), picture: picture, width: 8, height: 8) != nil)
        #expect(try await previews.draw(ticket: old, preview: a, effect, values: effect.values(), picture: picture, width: 8, height: 8) == nil)
    }

    @Test func hugeOrZeroDimensionsThrowInsteadOfCrashing() throws {
        let effect = try #require(EffectCatalog.effect(id: "rounded-pixels"))
        let renderer = try EffectRenderer()
        let picture = TestPicture.scene(width: 4, height: 4)
        #expect(throws: EffectRenderer.Failure.self) {
            try renderer.render(effect, values: effect.values(), picture: picture, width: 0, height: 4)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try renderer.render(effect, values: effect.values(), picture: picture,
                                width: EffectRenderer.maxTextureDimension + 1, height: 4)
        }
        #expect(throws: EffectRenderer.Failure.self) {
            try renderer.render(effect, values: effect.values(), picture: picture, width: Int.max, height: Int.max)
        }
    }

    @Test func customPreviewImageRendersThroughEffect() async throws {
        let effect = try #require(EffectCatalog.effect(id: "crt-tv"))
        let previews = try EffectPreviewRenderer()
        let custom = try EffectRenderer.image([UInt8](repeating: 200, count: 16 * 16 * 4), width: 16, height: 16)
        let out = try await previews.render(effect, values: effect.values(["blur": 0, "bleed": 0]),
                                            picture: custom, width: 64, height: 64)
        let image = try #require(out)
        #expect(image.width == 64 && image.height == 64)
    }

    /// SHADERKIT_SHEET=<folder> swift test writes each effect's preview as a PNG, to look at.
    @Test func writeSheetWhenAsked() throws {
        guard let folder = ProcessInfo.processInfo.environment["SHADERKIT_SHEET"] else { return }
        let renderer = try EffectRenderer()
        let picture = TestPicture.scene()
        for effect in EffectCatalog.all {
            let out = try renderer.render(effect, values: effect.values(), picture: picture, width: 960, height: 640)
            let url = URL(filePath: folder).appending(path: "\(effect.id).png") as CFURL
            let dest = try #require(CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(dest, out, nil)
            #expect(CGImageDestinationFinalize(dest))
        }
    }

    static func meanBrightness(_ image: CGImage) -> Double {
        let (bytes, w, h) = try! EffectRenderer.rgba(image)
        var sum = 0.0
        for i in stride(from: 0, to: w * h * 4, by: 4) { sum += Double(bytes[i]) + Double(bytes[i + 1]) + Double(bytes[i + 2]) }
        return sum / Double(w * h * 3)
    }
}

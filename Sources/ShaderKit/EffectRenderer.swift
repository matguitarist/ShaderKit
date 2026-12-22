import CoreGraphics
import Foundation
import Metal

/// Draws a picture through an effect off screen, the same way a host draws a game: for previews in
/// settings and for tests. Not thread-safe and it waits for the GPU: use one per thread, never on the
/// main actor in an app; `EffectPreviewRenderer` wraps one off the main actor for settings screens.
public final class EffectRenderer {
    public enum Failure: Error, Equatable, Sendable, CustomStringConvertible, LocalizedError {
        case noMetal
        case compile(effect: String, message: String)
        case render(String)

        public var description: String {
            localizedDescription(for: Locale(identifier: "en"))
        }

        public var errorDescription: String? {
            localizedDescription(for: Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"))
        }

        /// The error message in `locale`'s language (French when `locale` is French, else English).
        public func localizedDescription(for locale: Locale = .current) -> String {
            let isFrench = locale.language.languageCode == .french
            switch self {
            case .noMetal:
                return isFrench
                    ? "Cet appareil ne dispose d’aucun processeur graphique Metal."
                    : "This device has no Metal GPU."
            case .compile(let effect, let message):
                return isFrench
                    ? "L’effet \(effect) ne se compile pas : \(message)"
                    : "The effect \(effect) doesn't compile: \(message)"
            case .render(let message):
                return isFrench
                    ? "Impossible d’afficher l’effet : \(message)"
                    : "The effect couldn't draw: \(message)"
            }
        }
    }

    /// Maximum 2D texture dimension accepted for rendering.
    public static let maxTextureDimension = 16_384
    /// Maximum number of compiled pipelines retained before evicting the least recently used.
    static let maxCachedPipelines = 32

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pipelines = LRUCache<String, MTLRenderPipelineState>(capacity: maxCachedPipelines)
    /// The last picture's identity and its uploaded texture (never retains the CPU-side `CGImage`).
    private var source: (identity: SourceIdentity, texture: MTLTexture)?
    /// The last output texture, kept while the size stays the same.
    private var target: MTLTexture?
    /// How many times a picture was copied to the GPU, so a test can see the texture is kept.
    private(set) var sourceUploads = 0
    private static let format = MTLPixelFormat.rgba8Unorm
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    var cachedPipelineCount: Int { pipelines.count }

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Failure.noMetal }
        self.device = device
        self.queue = queue
    }

    /// Compiles the effect (once) the way a host does, so a test can check it.
    public func prepare(_ effect: Effect) throws {
        _ = try pipeline(for: effect)
    }

    private func pipeline(for effect: Effect) throws -> MTLRenderPipelineState {
        let key = Self.cacheKey(for: effect)
        if let p = pipelines.get(key) { return p }
        do {
            let library = try device.makeLibrary(source: effect.program, options: MTLCompileOptions())
            guard let vertex = library.makeFunction(name: "sk_vertex"), let fragment = library.makeFunction(name: "sk_fragment") else {
                throw Failure.compile(effect: effect.id, message: "sk_vertex or sk_fragment is missing")
            }
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vertex
            desc.fragmentFunction = fragment
            desc.colorAttachments[0].pixelFormat = Self.format
            let p = try device.makeRenderPipelineState(descriptor: desc)
            pipelines.set(key, value: p)
            return p
        } catch let error as Failure {
            throw error
        } catch {
            throw Failure.compile(effect: effect.id, message: error.localizedDescription)
        }
    }

    /// What a compiled pipeline is cached under: the whole program, so two effects share one only
    /// when they compile the same text (a hash of the source could collide and draw the wrong effect).
    static func cacheKey(for effect: Effect) -> String { effect.program }

    /// Validates dimensions against `1...maxDimension` and guards against integer overflow in byte counts.
    static func validateDimensions(width: Int, height: Int, maxDimension: Int = maxTextureDimension) throws -> (bytesPerRow: Int, byteCount: Int) {
        guard width > 0, height > 0 else { throw Failure.render("no size") }
        guard width <= maxDimension, height <= maxDimension else {
            throw Failure.render("size \(width)x\(height) exceeds maximum \(maxDimension)")
        }
        let (pixels, pixelOverflow) = width.multipliedReportingOverflow(by: height)
        let (bytesPerRow, rowOverflow) = width.multipliedReportingOverflow(by: 4)
        let (byteCount, byteOverflow) = pixels.multipliedReportingOverflow(by: 4)
        guard !pixelOverflow, !rowOverflow, !byteOverflow else {
            throw Failure.render("size \(width)x\(height) overflows")
        }
        return (bytesPerRow, byteCount)
    }

    /// The picture drawn through the effect at `width` x `height` pixels. `values` are in the
    /// effect's order (see `Effect.values`); `frame` and `time` feed effects that move.
    public func render(_ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
                       frame: UInt32 = 0, time: Float = 0) throws -> CGImage {
        let (bytesPerRow, byteCount) = try Self.validateDimensions(width: width, height: height)
        let pipeline = try pipeline(for: effect)
        let input = try sourceTexture(for: picture)
        let sw = input.width, sh = input.height
        let output = try targetTexture(width: width, height: height)

        var uniforms = Uniforms(sourceSize: (Float(sw), Float(sh)), outputSize: (Float(width), Float(height)),
                                params: (0, 0, 0, 0, 0, 0, 0, 0), frame: frame, time: time)
        withUnsafeMutableBytes(of: &uniforms.params) { raw in
            let p = raw.bindMemory(to: Float.self)
            for (i, v) in values.prefix(8).enumerated() { p[i] = v }
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw Failure.render("no command buffer")
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(input, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.size, index: 4)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        #if os(macOS)
        if output.storageMode == .managed {
            guard let blit = buffer.makeBlitCommandEncoder() else {
                throw Failure.render("no blit encoder")
            }
            blit.synchronize(resource: output)
            blit.endEncoding()
        }
        #endif
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw Failure.render(error.localizedDescription) }

        var data = Data(count: byteCount)
        try data.withUnsafeMutableBytes { raw in
            guard let baseAddress = raw.baseAddress else { throw Failure.render("can't read the picture") }
            output.getBytes(baseAddress, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return try Self.image(data, width: width, height: height)
    }

    private var storageMode: MTLStorageMode {
        #if os(macOS)
        device.hasUnifiedMemory ? .shared : .managed
        #else
        .shared
        #endif
    }

    /// The picture's texture, made again only when the picture's identity or geometry changes.
    private func sourceTexture(for picture: CGImage) throws -> MTLTexture {
        let identity = SourceIdentity(picture)
        if let source, source.identity == identity { return source.texture }
        let (pixels, sw, sh) = try Self.rgba(picture)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: sw, height: sh, mipmapped: false)
        desc.usage = .shaderRead
        desc.storageMode = storageMode
        guard let texture = device.makeTexture(descriptor: desc) else { throw Failure.render("no texture") }
        try pixels.withUnsafeBytes { raw in
            guard let baseAddress = raw.baseAddress else { throw Failure.render("can't read the picture") }
            texture.replace(region: MTLRegionMake2D(0, 0, sw, sh), mipmapLevel: 0, withBytes: baseAddress, bytesPerRow: sw * 4)
        }
        source = (identity, texture)
        sourceUploads += 1
        return texture
    }

    private func targetTexture(width: Int, height: Int) throws -> MTLTexture {
        if let target, target.width == width, target.height == height { return target }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = storageMode
        guard let texture = device.makeTexture(descriptor: desc) else { throw Failure.render("no texture") }
        target = texture
        return texture
    }

    private struct SourceIdentity: Equatable {
        let imageID: ObjectIdentifier
        let providerID: ObjectIdentifier?
        let width: Int
        let height: Int
        let bytesPerRow: Int
        let bitsPerComponent: Int
        let bitsPerPixel: Int

        init(_ image: CGImage) {
            imageID = ObjectIdentifier(image)
            providerID = image.dataProvider.map(ObjectIdentifier.init)
            width = image.width
            height = image.height
            bytesPerRow = image.bytesPerRow
            bitsPerComponent = image.bitsPerComponent
            bitsPerPixel = image.bitsPerPixel
        }
    }

    /// Simple bounded LRU cache used for compiled Metal pipelines.
    struct LRUCache<Key: Hashable, Value> {
        let capacity: Int
        private var storage: [Key: Value] = [:]
        private var order: [Key] = []

        init(capacity: Int) {
            self.capacity = max(1, capacity)
        }

        var count: Int { storage.count }

        mutating func get(_ key: Key) -> Value? {
            guard let value = storage[key] else { return nil }
            if let idx = order.firstIndex(of: key) {
                order.remove(at: idx)
                order.append(key)
            }
            return value
        }

        mutating func set(_ key: Key, value: Value) {
            if storage[key] != nil {
                if let idx = order.firstIndex(of: key) { order.remove(at: idx) }
            }
            storage[key] = value
            order.append(key)
            while order.count > capacity {
                let evicted = order.removeFirst()
                storage.removeValue(forKey: evicted)
            }
        }
    }

    /// Matches the prelude's SKUniforms: 56 bytes.
    struct Uniforms {
        var sourceSize: (Float, Float)
        var outputSize: (Float, Float)
        var params: (Float, Float, Float, Float, Float, Float, Float, Float)
        var frame: UInt32
        var time: Float
    }

    static func rgba(_ image: CGImage) throws -> ([UInt8], Int, Int) {
        let w = image.width, h = image.height
        let (bytesPerRow, byteCount) = try validateDimensions(width: w, height: h)
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                      space: Self.colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { throw Failure.render("can't read the picture") }
        return (bytes, w, h)
    }

    static func image(_ data: Data, width: Int, height: Int) throws -> CGImage {
        let (bytesPerRow, byteCount) = try validateDimensions(width: width, height: height)
        guard data.count >= byteCount else { throw Failure.render("can't make the picture") }
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
                                  space: Self.colorSpace,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw Failure.render("can't make the picture") }
        return image
    }

    static func image(_ bytes: [UInt8], width: Int, height: Int) throws -> CGImage {
        try image(Data(bytes), width: width, height: height)
    }
}

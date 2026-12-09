import CoreGraphics
import Foundation
import Metal

/// Draws a picture through an effect off screen, the same way a host draws a game: for previews in
/// settings and for tests. Not thread-safe and it waits for the GPU: use one per thread, never on the
/// main actor in an app; `EffectPreviewRenderer` wraps one off the main actor for settings screens.
public final class EffectRenderer {
    public enum Failure: Error, CustomStringConvertible {
        case noMetal
        case compile(effect: String, message: String)
        case render(String)

        public var description: String {
            switch self {
            case .noMetal: "This device has no Metal GPU."
            case .compile(let effect, let message): "The effect \(effect) doesn't compile: \(message)"
            case .render(let message): "The effect couldn't draw: \(message)"
            }
        }
    }

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    /// The last picture and its texture: a preview draws the same picture again and again.
    private var source: (picture: CGImage, texture: MTLTexture)?
    /// The last output texture, kept while the size stays the same.
    private var target: MTLTexture?
    /// How many times a picture was copied to the GPU, so a test can see the texture is kept.
    private(set) var sourceUploads = 0
    private static let format = MTLPixelFormat.rgba8Unorm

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
        if let p = pipelines[key] { return p }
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
            pipelines[key] = p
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

    /// The picture drawn through the effect at `width` x `height` pixels. `values` are in the
    /// effect's order (see `Effect.values`); `frame` and `time` feed effects that move.
    public func render(_ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
                       frame: UInt32 = 0, time: Float = 0) throws -> CGImage {
        let pipeline = try pipeline(for: effect)
        guard width > 0, height > 0 else { throw Failure.render("no size") }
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
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw Failure.render(error.localizedDescription) }

        var out = [UInt8](repeating: 0, count: width * height * 4)
        out.withUnsafeMutableBytes { output.getBytes($0.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0) }
        return try Self.image(out, width: width, height: height)
    }

    /// The picture's texture, made again only when the picture is another object.
    private func sourceTexture(for picture: CGImage) throws -> MTLTexture {
        if let source, source.picture === picture { return source.texture }
        let (pixels, sw, sh) = try Self.rgba(picture)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: sw, height: sh, mipmapped: false)
        desc.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: desc) else { throw Failure.render("no texture") }
        pixels.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, sw, sh), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: sw * 4) }
        source = (picture, texture)
        sourceUploads += 1
        return texture
    }

    private func targetTexture(width: Int, height: Int) throws -> MTLTexture {
        if let target, target.width == width, target.height == height { return target }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc) else { throw Failure.render("no texture") }
        target = texture
        return texture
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
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { throw Failure.render("can't read the picture") }
        return (bytes, w, h)
    }

    static func image(_ bytes: [UInt8], width: Int, height: Int) throws -> CGImage {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw Failure.render("can't make the picture") }
        return image
    }
}

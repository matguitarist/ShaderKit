import CoreGraphics
import Foundation
import os

/// Draws effect previews off the main actor, for a settings screen whose sliders ask for a new
/// picture on every change. It keeps one `EffectRenderer` (compiled pipelines, the picture's texture)
/// between calls, and only the latest request is drawn: one that a newer request overtook while it
/// waited returns nil without touching the GPU.
///
///     let image = try await previews.render(effect, values: effect.values(chosen), picture: scene,
///                                           width: 720, height: 480)   // nil: a newer one is coming
public actor EffectPreviewRenderer {
    private let renderer: EffectRenderer
    /// The newest request's number, taken before the call waits for the actor.
    private nonisolated let newest = OSAllocatedUnfairLock(initialState: 0)

    /// Throws `EffectRenderer.Failure.noMetal` where there is no Metal device.
    public init() throws {
        renderer = try EffectRenderer()
    }

    /// The picture drawn through the effect, as `EffectRenderer.render` draws it, or nil when a newer
    /// request came in (or the task was cancelled) before this one's turn: show the newer one instead.
    public nonisolated func render(_ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
                                   frame: UInt32 = 0, time: Float = 0) async throws -> CGImage? {
        let ticket = takeTicket()
        return try await draw(ticket: ticket, effect, values: values, picture: picture, width: width, height: height,
                              frame: frame, time: time)
    }

    /// Compiles the effect ahead of the first preview, off the main actor.
    public func prepare(_ effect: Effect) throws {
        try renderer.prepare(effect)
    }

    nonisolated func takeTicket() -> Int {
        newest.withLock { $0 += 1; return $0 }
    }

    func draw(ticket: Int, _ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
              frame: UInt32 = 0, time: Float = 0) throws -> CGImage? {
        guard !Task.isCancelled, newest.withLock({ $0 }) == ticket else { return nil }
        return try renderer.render(effect, values: values, picture: picture, width: width, height: height,
                                   frame: frame, time: time)
    }

    /// How many times a picture was copied to the GPU (a test checks the texture is kept).
    var sourceUploads: Int { renderer.sourceUploads }
}

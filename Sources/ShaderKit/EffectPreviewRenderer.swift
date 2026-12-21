import CoreGraphics
import Foundation
import os

/// Draws effect previews off the main actor, for a settings screen whose sliders ask for a new
/// picture on every change. It keeps one `EffectRenderer` (compiled pipelines, the picture's texture)
/// between calls, and only the latest request is drawn: one that a newer request overtook while it
/// waited returns nil without touching the GPU. Previews on screen together each pass their own
/// `preview` id, so one never overtakes another.
///
///     let image = try await previews.render(effect, values: effect.values(chosen), picture: scene,
///                                           width: 720, height: 480)   // nil: a newer one is coming
public actor EffectPreviewRenderer {
    private let renderer: EffectRenderer
    private struct Tickets {
        var last = 0
        /// Each preview's newest request, forgotten once it has had its turn.
        var newest: [UUID?: Int] = [:]
    }
    /// Request numbers, taken before the call waits for the actor.
    private nonisolated let tickets = OSAllocatedUnfairLock(initialState: Tickets())

    /// Throws `EffectRenderer.Failure.noMetal` where there is no Metal device.
    public init() throws {
        renderer = try EffectRenderer()
    }

    /// The picture drawn through the effect, as `EffectRenderer.render` draws it, or nil when a newer
    /// request for the same `preview` came in (or the task was cancelled) before this one's turn: show
    /// the newer one instead.
    public nonisolated func render(_ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
                                   frame: UInt32 = 0, time: Float = 0, preview: UUID? = nil) async throws -> CGImage? {
        let ticket = takeTicket(for: preview)
        return try await draw(ticket: ticket, preview: preview, effect, values: values, picture: picture, width: width, height: height,
                              frame: frame, time: time)
    }

    /// Compiles the effect ahead of the first preview, off the main actor.
    public func prepare(_ effect: Effect) throws {
        try renderer.prepare(effect)
    }

    nonisolated func takeTicket(for preview: UUID? = nil) -> Int {
        tickets.withLock {
            $0.last += 1
            $0.newest[preview] = $0.last
            return $0.last
        }
    }

    func draw(ticket: Int, preview: UUID? = nil, _ effect: Effect, values: [Float], picture: CGImage, width: Int, height: Int,
              frame: UInt32 = 0, time: Float = 0) throws -> CGImage? {
        let isNewest = tickets.withLock {
            guard $0.newest[preview] == ticket else { return false }
            $0.newest[preview] = nil
            return true
        }
        guard isNewest, !Task.isCancelled else { return nil }
        return try renderer.render(effect, values: values, picture: picture, width: width, height: height,
                                   frame: frame, time: time)
    }

    /// How many times a picture was copied to the GPU (a test checks the texture is kept).
    var sourceUploads: Int { renderer.sourceUploads }
}

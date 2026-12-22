import CoreGraphics
import Foundation

/// A small made-up pixel-art scene to preview effects on: sky bands, a sun, hills, bricks, a robot and
/// diagonal edges. Drawn in code, so a preview never needs a game's own art.
public enum TestPicture {
    public static func scene(width: Int = 240, height: Int = 160) -> CGImage {
        let width = min(max(1, width), EffectRenderer.maxTextureDimension)
        let height = min(max(1, height), EffectRenderer.maxTextureDimension)
        var data = Data(count: width * height * 4)
        data.withUnsafeMutableBytes { raw in
            guard let px = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            for i in stride(from: 0, to: width * height * 4, by: 4) {
                px[i] = 255; px[i + 1] = 255; px[i + 2] = 255; px[i + 3] = 255
            }
            func set(_ x: Int, _ y: Int, _ c: (Int, Int, Int)) {
                guard x >= 0, y >= 0, x < width, y < height else { return }
                let i = (y * width + x) * 4
                px[i] = UInt8(c.0); px[i + 1] = UInt8(c.1); px[i + 2] = UInt8(c.2); px[i + 3] = 255
            }
            let horizon = max(1, height * 5 / 8)
            for y in 0..<height {
                for x in 0..<width {
                    if y < horizon {
                        // Sky in eight flat bands, as a 15-bit console would draw a gradient.
                        let band = y * 8 / horizon
                        set(x, y, (40 + band * 18, 60 + band * 20, 150 + band * 12))
                    } else {
                        // Bricks: two rows per 8 pixels, offset every other row, with dark mortar.
                        let row = (y - horizon) / 6
                        let bx = (x + (row % 2) * 6) % 12
                        let mortar = (y - horizon) % 6 == 0 || bx == 0
                        set(x, y, mortar ? (70, 40, 30) : (row % 2 == 0 ? (170, 90, 60) : (150, 80, 55)))
                    }
                }
            }
            // Sun.
            let sun = (width * 3 / 4, height / 4, height / 10)
            for y in (sun.1 - sun.2)...(sun.1 + sun.2) {
                for x in (sun.0 - sun.2)...(sun.0 + sun.2) where (x - sun.0) * (x - sun.0) + (y - sun.1) * (y - sun.1) <= sun.2 * sun.2 {
                    set(x, y, (250, 220, 90))
                }
            }
            // Two hills with stepped diagonal edges.
            let hillTop = min(horizon, height)
            for x in 0..<width {
                let a = horizon - max(0, 34 - abs(x - width / 4) / 2)
                let b = horizon - max(0, 22 - abs(x - width * 2 / 3) * 2 / 3)
                for y in max(0, min(a, b))..<hillTop {
                    set(x, y, y >= a && (y < b || a < b) ? (60, 150, 70) : (90, 180, 90))
                }
            }
            // A small robot: head, eye, body, legs.
            let rx = width / 2 - 6, ry = horizon - 22
            let robot = [
                "..XXXXXXXX..",
                "..XWWXXWWX..",
                "..XXXXXXXX..",
                "....XXXX....",
                ".XXXXXXXXXX.",
                "XXXXRRRRXXXX",
                "XX.XXXXXX.XX",
                "XX.XXXXXX.XX",
                "...XX..XX...",
                "...XX..XX...",
                "..XXX..XXX..",
            ]
            for (dy, line) in robot.enumerated() {
                for (dx, ch) in line.enumerated() {
                    let c: (Int, Int, Int)? = switch ch {
                    case "X": (220, 225, 235)
                    case "W": (30, 30, 40)
                    case "R": (230, 60, 60)
                    default: nil
                    }
                    if let c { for sy in 0..<2 { set(rx + dx, ry + dy * 2 + sy, c) } }
                }
            }
        }
        return try! EffectRenderer.image(data, width: width, height: height)
    }
}

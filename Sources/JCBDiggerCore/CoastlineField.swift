import Foundation

/// Picture-only coastline for the Hi-Res island: a signed distance to a natural-looking waterline,
/// traced from the square tile map. The rules never read this; land and sea are still decided by `tileAt`.
///
/// Distances are in Hi-Res points (tile = 204.8 × 87.5), positive on land. x runs right, y runs DOWN from the map's top.
public struct CoastlineField: Sendable {
    public static let tileW: Float = 204.8
    public static let tileH: Float = 87.5
    public static let range: Float = 160          // distances are clamped to ±range
    public static let width = 512, height = 350   // one sample every 8 points
    static let step: Float = 8

    public let distance: [Float]

    /// `sea` has one entry per map cell, row 0 at the top. Everything outside the map is sea.
    public init(sea: [Bool]) {
        let w = Self.width, h = Self.height, step = Self.step
        let cols = JCBDiggerGame.mapWidth, rows = JCBDiggerGame.mapHeight
        precondition(sea.count == cols * rows)

        // 1. Blur the blocky map (exact Gaussian over each cell), which rounds every corner, inner and outer.
        let sigma: Float = 30
        func weights(count: Int, cells: Int, size: Float) -> [Float] {
            var out = [Float](repeating: 0, count: count * cells)
            for i in 0..<count {
                let p = (Float(i) + 0.5) * step
                for c in 0..<cells {
                    let a = (Float(c) * size - p) / (sigma * 1.41421356), b = (Float(c + 1) * size - p) / (sigma * 1.41421356)
                    out[i * cells + c] = 0.5 * (erff(b) - erff(a))
                }
            }
            return out
        }
        let wx = weights(count: w, cells: cols, size: Self.tileW)
        let wy = weights(count: h, cells: rows, size: Self.tileH)
        var rowBlur = [Float](repeating: 0, count: rows * w)
        for r in 0..<rows {
            for x in 0..<w {
                var s: Float = 0
                for c in 0..<cols where !sea[r * cols + c] { s += wx[x * cols + c] }
                rowBlur[r * w + x] = s
            }
        }
        var f = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for r in 0..<rows where wy[y * rows + r] > 1e-5 {
                let k = wy[y * rows + r]
                for x in 0..<w { f[y * w + x] += k * rowBlur[r * w + x] }
            }
        }
        for i in 0..<f.count { f[i] -= 0.5 }

        // 2. True distance to the f = 0 contour, found by marching squares.
        var d2 = [Float](repeating: Self.range * Self.range, count: w * h)
        let reach = Int(Self.range / step) + 1
        func splat(_ ax: Float, _ ay: Float, _ bx: Float, _ by: Float) {
            let dx = bx - ax, dy = by - ay
            let len2 = max(dx * dx + dy * dy, 1e-9)
            let mx = Int(ax), my = Int(ay)
            for y in max(0, my - reach)...min(h - 1, my + reach) {
                for x in max(0, mx - reach)...min(w - 1, mx + reach) {
                    let px = Float(x) - ax, py = Float(y) - ay
                    let t = max(0, min(1, (px * dx + py * dy) / len2))
                    let ex = px - t * dx, ey = py - t * dy
                    let v = (ex * ex + ey * ey) * step * step
                    if v < d2[y * w + x] { d2[y * w + x] = v }
                }
            }
        }
        for y in 0..<(h - 1) {
            for x in 0..<(w - 1) {
                let a = f[y * w + x], b = f[y * w + x + 1], c = f[(y + 1) * w + x + 1], d = f[(y + 1) * w + x]
                let X = Float(x), Y = Float(y)
                var p: [(Float, Float)] = []
                if (a > 0) != (b > 0) { p.append((X + a / (a - b), Y)) }
                if (b > 0) != (c > 0) { p.append((X + 1, Y + b / (b - c))) }
                if (c > 0) != (d > 0) { p.append((X + d / (d - c), Y + 1)) }
                if (d > 0) != (a > 0) { p.append((X, Y + a / (a - d))) }
                if p.count >= 2 { splat(p[0].0, p[0].1, p[1].0, p[1].1) }
                if p.count == 4 { splat(p[2].0, p[2].1, p[3].0, p[3].1) }
            }
        }

        // 3. Wander in and out a little so no stretch is ruler-straight. The offset is bounded, so the waterline
        //    always stays close to the edge the rules use, and sits slightly inland so a dumped Meanie lands in water.
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                let px = (Float(x) + 0.5) * step, py = (Float(y) + 0.5) * step
                let wander = (Self.noise(px / 150, py / 110, 1) - 0.5) * 34 + (Self.noise(px / 58, py / 46, 2) - 0.5) * 15
                let v = (f[i] > 0 ? 1 : -1) * d2[i].squareRoot() - 7 + wander
                out[i] = max(-Self.range, min(Self.range, v))
            }
        }
        distance = out
    }

    /// Distance at a point in Hi-Res points from the map's top-left.
    public func distance(x: Float, y: Float) -> Float {
        let gx = max(0, min(Float(Self.width - 1), x / Self.step - 0.5)), gy = max(0, min(Float(Self.height - 1), y / Self.step - 0.5))
        let x0 = min(Self.width - 2, Int(gx)), y0 = min(Self.height - 2, Int(gy))
        let fx = gx - Float(x0), fy = gy - Float(y0), i = y0 * Self.width + x0
        let top = distance[i] * (1 - fx) + distance[i + 1] * fx
        let bot = distance[i + Self.width] * (1 - fx) + distance[i + Self.width + 1] * fx
        return top * (1 - fy) + bot * fy
    }

    private static func noise(_ x: Float, _ y: Float, _ seed: UInt32) -> Float {
        func h(_ ix: Int32, _ iy: Int32) -> Float {
            var n = UInt32(bitPattern: ix) &* 374_761_393 &+ UInt32(bitPattern: iy) &* 668_265_263 &+ seed &* 2_246_822_519
            n = (n ^ (n >> 13)) &* 1_274_126_177
            return Float((n ^ (n >> 16)) & 0xFFFF) / 65535
        }
        let ix = floorf(x), iy = floorf(y)
        let fx = x - ix, fy = y - iy
        let ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy)
        let a = Int32(ix), b = Int32(iy)
        return (h(a, b) * (1 - ux) + h(a + 1, b) * ux) * (1 - uy) + (h(a, b + 1) * (1 - ux) + h(a + 1, b + 1) * ux) * uy
    }
}

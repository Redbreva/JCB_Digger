import Foundation
import JCBDiggerCore

/// One bush, stone, lily pad... of a map cell. The scatter is worked out from the cell's position, so it never changes.
struct ObstaclePiece {
    let sprite: String
    let x: Float, y: Float   // Hi-Res points from the map's top-left, y down, where the piece meets the ground
    let scale: Float
    let shadow: Bool

    /// `same` says which neighbouring cells hold the same thing; pieces keep back from the other sides.
    /// `cleared` runs 0...1 as the shovel works: pieces go one after another.
    static func layout(tile: UInt8, col: Int, row: Int, same: (up: Bool, down: Bool, left: Bool, right: Bool), coast: CoastlineField, cleared: Float) -> [ObstaclePiece] {
        let kind: (name: String, variants: Int, across: Int, down: Int, size: ClosedRange<Float>, skip: Float)
        switch tile {
        case 1: kind = ("bush", 5, 4, 2, 0.74...1.26, 0)
        case 2: kind = ("stone", 6, 5, 2, 0.40...0.98, 0.18)
        case 4: kind = ("lily", 3, 3, 2, 0.70...1.00, 0.45)
        case 5: kind = ("thistle", 4, 4, 2, 0.70...1.20, 0.12)
        default: return []
        }
        let tw = CoastlineField.tileW, th = CoastlineField.tileH
        var seed = UInt32(truncatingIfNeeded: (col &* 7919) ^ (row &* 104_729)) &+ UInt32(tile) &* 0x9E37_79B9 | 1
        func rnd() -> Float {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            return Float(seed >> 8) / Float(1 << 24)
        }
        for _ in 0..<4 { _ = rnd() }

        let cx = (Float(col) + 0.5) * tw, cy = (Float(row) + 0.5) * th
        var out: [ObstaclePiece] = []
        func put(_ sprite: String, _ px: Float, _ py: Float, _ scale: Float, shadow: Bool) {
            // Keep clear of the beach: slide towards, then past, the middle of the cell until there is turf around it
            var x = px, y = py
            for step in 1...6 where coast.distance(x: x, y: y) < 54 {
                let k = 1 - Float(step) * 0.29
                x = cx + (px - cx) * k; y = cy + (py - cy) * k
            }
            out.append(ObstaclePiece(sprite: sprite, x: x, y: y, scale: scale, shadow: shadow))
        }
        // Stones and lilies must stay on their bed, whose edge wanders
        let inset: SIMD2<Float> = tile == 4 ? SIMD2(46, 26) : (tile == 2 ? SIMD2(30, 20) : .zero)
        let minX = cx - tw / 2 + (same.left ? 0 : inset.x), maxX = cx + tw / 2 - (same.right ? 0 : inset.x)
        let minY = cy - th / 2 + (same.up ? 0 : inset.y), maxY = cy + th / 2 - (same.down ? 0 : inset.y * 0.7)
        for j in 0..<kind.down {
            for i in 0..<kind.across {
                let skip = rnd(), jx = rnd() - 0.5, jy = rnd() - 0.5, size = rnd(), variant = rnd()
                if skip < kind.skip { continue }
                let stepX = tw / Float(kind.across), stepY = th / Float(kind.down)
                let stagger: Float = j % 2 == 0 ? -0.14 : 0.14
                put("\(kind.name)_\(min(kind.variants - 1, Int(variant * Float(kind.variants))))",
                    min(maxX, max(minX, cx - tw / 2 + (Float(i) + 0.5 + stagger + jx * 0.60) * stepX)),
                    min(maxY, max(minY, cy - th / 2 + (Float(j) + 0.62 + jy * 0.80) * stepY)),
                    kind.size.lowerBound + (kind.size.upperBound - kind.size.lowerBound) * size,
                    shadow: tile != 4)
            }
        }
        if tile == 4, !same.up {
            for i in 0..<2 where rnd() > 0.25 {
                put("reeds_\(i)", cx + (rnd() - 0.5) * tw * 0.8, cy - th * 0.40 + rnd() * 6, 0.8 + rnd() * 0.25, shadow: false)
            }
        }
        guard cleared > 0 else { return out }
        let left = (1 - cleared) * Float(out.count)
        return out.enumerated().compactMap { n, p in
            let s = min(1, left - Float(n))
            return s <= 0.05 ? nil : ObstaclePiece(sprite: p.sprite, x: p.x, y: p.y, scale: p.scale * s, shadow: p.shadow)
        }
    }
}

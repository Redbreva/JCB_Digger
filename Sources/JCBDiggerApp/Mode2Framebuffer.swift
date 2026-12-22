import Foundation
import JCBDiggerCore

/// Renders the exact 160 × 256 BBC Micro MODE 2 gameplay viewport into an RGBA8 buffer
/// using the extracted palette (&0D11 + stage logical-15 swap &0E43) and all 39 sprites.
final class Mode2Framebuffer {
    static let width = 160
    static let height = 256

    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    private var paletteRGBA = [(UInt8, UInt8, UInt8)](repeating: (0, 0, 0), count: 16)

    func updatePalette(stage: Int) {
        let l2p = JCBDiggerAssets.paletteLogicalToPhysical
        let rgb = JCBDiggerAssets.physicalRGB
        let logical15 = JCBDiggerAssets.levelLogical15Cycle[min(4, max(0, stage))]
        for i in 0..<16 {
            let phys = (i == 15) ? Int(logical15 & 7) : Int(l2p[i] & 7)
            paletteRGBA[i] = rgb[phys]
        }
    }

    func clear(logicalColour: Int = 0) {
        let (r, g, b) = paletteRGBA[logicalColour & 15]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            pixels[i] = r
            pixels[i + 1] = g
            pixels[i + 2] = b
            pixels[i + 3] = 255
        }
    }

    /// Blits a decoded MODE 2 sprite (top-left pixel coords in 160x256 space).
    /// Logical colour 0 is treated as transparent for foreground sprites.
    func blitSprite(_ id: Int, x: Int, y: Int, transparentZero: Bool = true) {
        guard id >= 0 && id < JCBDiggerAssets.sprites.count else { return }
        let sp = JCBDiggerAssets.sprites[id]
        let sw = sp.width
        let sh = sp.height
        let spPixels = sp.pixels
        for sy in 0..<sh {
            let dy = y + sy
            if dy < 0 || dy >= Self.height { continue }
            let srcRow = sy * sw
            let dstRow = dy * Self.width
            for sx in 0..<sw {
                let dx = x + sx
                if dx < 0 || dx >= Self.width { continue }
                let lc = Int(spPixels[srcRow + sx] & 15)
                if transparentZero && lc == 0 { continue }
                let (r, g, b) = paletteRGBA[lc]
                let o = (dstRow + dx) * 4
                pixels[o] = r
                pixels[o + 1] = g
                pixels[o + 2] = b
                pixels[o + 3] = 255
            }
        }
    }

    /// Draws an opaque 16×16 terrain tile (tileID 0..5 -> spriteID 24..29).
    /// Applies simple rounded shoreline edge masking against sea (tile 3) matching c1ef7..c1f49.
    private func blitTerrainSubtile(tile: UInt8, x: Int, y: Int, roundMaskID: Int?) {
        let spriteID = 24 + Int(min(5, tile))
        blitSprite(spriteID, x: x, y: y, transparentZero: false)
        if let mid = roundMaskID, mid >= 30 && mid <= 33 {
            let mask = JCBDiggerAssets.sprites[mid]
            let sea = JCBDiggerAssets.sprites[27]
            for sy in 0..<16 {
                let dy = y + sy
                if dy < 0 || dy >= Self.height { continue }
                let rowOff = sy * 16
                let dstRow = dy * Self.width
                for sx in 0..<16 {
                    let dx = x + sx
                    if dx < 0 || dx >= Self.width { continue }
                    if mask.pixels[rowOff + sx] == 0 {
                        let lc = Int(sea.pixels[rowOff + sx] & 15)
                        let (r, g, b) = paletteRGBA[lc]
                        let o = (dstRow + dx) * 4
                        pixels[o] = r
                        pixels[o + 1] = g
                        pixels[o + 2] = b
                        pixels[o + 3] = 255
                    }
                }
            }
        }
    }

    private func mapCell(game: JCBDiggerGame, col: Int, row: Int) -> UInt8 {
        if col < 0 || col >= JCBDiggerGame.mapWidth || row < 0 || row >= JCBDiggerGame.mapHeight {
            return 3 // sea
        }
        return game.mapCells[row * JCBDiggerGame.mapWidth + col]
    }

    /// Full frame render matching sub_c14bc / c155e / sub_c173a.
    func render(game: JCBDiggerGame) {
        updatePalette(stage: game.stage)
        clear(logicalColour: 3) // Sea fallback

        let camX = game.camX // bytes (0..240)
        let camY = game.camY // scanlines from bottom (0..768)

        // 1. Draw visible 20×32 terrain map (each cell is 32 MODE-2 px wide × 32 scanlines high = 2×2 subtiles of 16×16)
        let firstCol = max(0, (camX >> 4) - 1)
        let lastCol = min(JCBDiggerGame.mapWidth - 1, ((camX + 80) >> 4) + 1)
        let topWorldY = camY + Self.height
        let firstRow = max(0, ((JCBDiggerGame.worldHeight - topWorldY) >> 5) - 1)
        let lastRow = min(JCBDiggerGame.mapHeight - 1, ((JCBDiggerGame.worldHeight - camY) >> 5) + 1)

        for row in firstRow...lastRow {
            let cellTopWorldY = JCBDiggerGame.worldHeight - row * 32
            let cellTopPy = Self.height - (cellTopWorldY - camY)
            for col in firstCol...lastCol {
                let tile = game.mapCells[row * JCBDiggerGame.mapWidth + col]
                let cellLeftPx = (col * 16 - camX) * 2
                let isLand = (tile != 3)

                let nSea = isLand && mapCell(game: game, col: col, row: row - 1) == 3
                let sSea = isLand && mapCell(game: game, col: col, row: row + 1) == 3
                let wSea = isLand && mapCell(game: game, col: col - 1, row: row) == 3
                let eSea = isLand && mapCell(game: game, col: col + 1, row: row) == 3

                blitTerrainSubtile(tile: tile, x: cellLeftPx, y: cellTopPy, roundMaskID: (nSea && wSea) ? 30 : nil)
                blitTerrainSubtile(tile: tile, x: cellLeftPx + 16, y: cellTopPy, roundMaskID: (nSea && eSea) ? 31 : nil)
                blitTerrainSubtile(tile: tile, x: cellLeftPx, y: cellTopPy + 16, roundMaskID: (sSea && wSea) ? 32 : nil)
                blitTerrainSubtile(tile: tile, x: cellLeftPx + 16, y: cellTopPy + 16, roundMaskID: (sSea && eSea) ? 33 : nil)

                // Live progressive clearing wipe so players immediately see the shovel shaving overgrowth into grass
                let cellIdx = row * JCBDiggerGame.mapWidth + col
                if cellIdx == game.clearTargetCell && game.clearProgress > 0 && (tile == 1 || tile == 2 || tile == 5) {
                    let frac = min(1.0, Float(game.clearProgress) / Float(max(1, game.clearProgressNeeded)))
                    let grass = paletteRGBA[Int(JCBDiggerAssets.sprites[24].pixels[0] & 15)]
                    let (gr, gg, gb) = grass
                    var wx0 = 0, wx1 = 32, wy0 = 0, wy1 = 32
                    switch game.player.facing {
                    case .right: wx1 = Int((Float(32) * frac).rounded())
                    case .left: wx0 = 32 - Int((Float(32) * frac).rounded())
                    case .down: wy1 = Int((Float(32) * frac).rounded())
                    case .up: wy0 = 32 - Int((Float(32) * frac).rounded())
                    }
                    for ly in wy0..<wy1 {
                        let dy = cellTopPy + ly
                        if dy < 0 || dy >= Self.height { continue }
                        let dstRow = dy * Self.width
                        for lx in wx0..<wx1 {
                            let dx = cellLeftPx + lx
                            if dx < 0 || dx >= Self.width { continue }
                            let o = (dstRow + dx) * 4
                            pixels[o] = gr; pixels[o + 1] = gg; pixels[o + 2] = gb; pixels[o + 3] = 255
                        }
                    }
                }
            }
        }

        // 2. Draw dug holes (sprites 34, 35, 36)
        for holeOpt in game.holes {
            guard let hole = holeOpt else { continue }
            let sx = hole.x - camX
            let sy = hole.y - camY
            let spriteID = 34 + min(2, max(0, hole.depth))
            blitSprite(spriteID, x: sx * 2, y: 255 - sy)
        }

        // 3. Draw meanies (sprites 20..23 = 4 directional views: 20=D, 21=L, 22=U, 23=R, with 2-scanline bob from c1bb8)
        for meanie in game.meanies where meanie.status != .dead {
            let sx = meanie.x - camX
            let sy = meanie.y - camY
            let bob = (meanie.status == .roaming && meanie.animTimer <= 2) ? 2 : 0
            let spriteID = 20 + meanie.facing.rawValue
            blitSprite(spriteID, x: sx * 2, y: 255 - (sy + bob))
        }

        // 4. Draw player JCB 3CX + front loader shovel + rear backhoe boom (c155e)
        if game.mode == .dying, let ds = game.dyingState {
            if ds.phase == 0 {
                let pSx = game.player.x - camX
                let pSy = game.player.y - camY
                drawJCB(sx: pSx, sy: pSy, player: game.player)
                blitSprite(37, x: ds.sprite37X * 2, y: 255 - ds.sprite37Y)
            } else {
                let pSx = game.player.x - camX
                let pSy = game.player.y - camY
                drawJCB(sx: pSx, sy: pSy, player: game.player)
                blitSprite(38, x: ds.overlayX * 2, y: 255 - ds.overlayY)
            }
        } else {
            let pSx = game.player.x - camX
            let pSy = game.player.y - camY
            drawJCB(sx: pSx, sy: pSy, player: game.player)
        }
    }

    /// Map View: the whole 20 × 32 island in one screen, 8 × 8 pixels a cell (every fourth pixel of the picture
    /// down, every fourth across), with markers for the holes, Meanies and digger.
    func renderMap(game: JCBDiggerGame, blink: Bool) {
        updatePalette(stage: game.stage)
        clear(logicalColour: 3)
        for row in 0..<JCBDiggerGame.mapHeight {
            for col in 0..<JCBDiggerGame.mapWidth {
                let sp = JCBDiggerAssets.sprites[24 + Int(min(5, game.mapCells[row * JCBDiggerGame.mapWidth + col]))]
                for y in 0..<8 {
                    for x in 0..<8 {
                        put(col * 8 + x, row * 8 + y, paletteRGBA[Int(sp.pixels[(y * 2) * sp.width + x * 2] & 15)])
                    }
                }
            }
        }
        // World bytes and scanlines to map pixels
        func marker(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: (UInt8, UInt8, UInt8)) {
            let cx = x / 2, cy = Self.height - y / 4
            for py in -1...h { for px in -1...w {
                let edge = py < 0 || px < 0 || py == h || px == w
                put(cx - w / 2 + px, cy - h / 2 + py, edge ? (0, 0, 0) : c)
            } }
        }
        // Frame round the part of the island on screen during play
        let vx = game.camX / 2, vy = Self.height - (game.camY + 256) / 4
        for i in 0..<40 { put(vx + i, vy, (255, 255, 255)); put(vx + i, vy + 63, (255, 255, 255)) }
        for i in 0..<64 { put(vx, vy + i, (255, 255, 255)); put(vx + 39, vy + i, (255, 255, 255)) }
        for case let hole? in game.holes { marker(hole.x + 3, hole.y - 8, 2, 4, (0, 0, 0)) }
        for m in game.meanies where m.status != .dead { marker(m.x + 2, m.y - 8, 3, 6, blink ? (255, 0, 255) : (255, 255, 255)) }
        let p = game.player, side = p.facing == .left || p.facing == .right
        marker(p.x + (side ? 6 : 3), p.y - (side ? 12 : 20), side ? 7 : 4, side ? 7 : 11, blink ? (255, 255, 0) : (255, 0, 0))
    }

    private func put(_ x: Int, _ y: Int, _ c: (UInt8, UInt8, UInt8)) {
        guard x >= 0, x < Self.width, y >= 0, y < Self.height else { return }
        let o = (y * Self.width + x) * 4
        pixels[o] = c.0; pixels[o + 1] = c.1; pixels[o + 2] = c.2; pixels[o + 3] = 255
    }

    private func drawJCB(sx: Int, sy: Int, player: PlayerState) {
        let dir = player.facing.rawValue
        let frontIdx = dir | (player.frontShovelLowered ? 0 : 4)
        let rearIdx = dir | (player.rearBackhoeLowered ? 4 : 0)

        // Rear backhoe boom (sprites 4..11)
        let bx = sx + JCBTables.backhoeOffsetX[rearIdx]
        let by = sy + JCBTables.backhoeOffsetY[rearIdx]
        blitSprite(4 + rearIdx, x: bx * 2, y: 255 - by)

        // JCB 3CX body (sprites 0..3)
        blitSprite(dir, x: sx * 2, y: 255 - sy)

        // Front loader shovel bucket (sprites 12..19)
        let fx = sx + JCBTables.shovelOffsetX[frontIdx]
        let fy = sy + JCBTables.shovelOffsetY[frontIdx]
        blitSprite(12 + frontIdx, x: fx * 2, y: 255 - fy)
    }
}

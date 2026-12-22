import CoreGraphics
import Foundation
import simd

/// Supersampled CoreGraphics procedural artwork for JCB Digger v1.0 (2027 Storybook 3D Miniature Diorama).
/// All sprites use top-down bitmap memory layout (row 0 = top) matching Atlas packing.
enum HiResArtwork {
    private static func makeCanvas(w: Int, h: Int, draw: (CGContext, CGFloat, CGFloat) -> Void) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        if let ctx = CGContext(
            data: &data, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) {
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            // Flip to intuitive top-down coordinates? Keep CoreGraphics bottom-up (y=0 bottom)
            // Wait: Atlas packs row 0 = top of image, and UV v0=bottom -> v1=top flips vertically,
            // so standard CGContext (y=0 bottom, y=h top) renders RIGHT-SIDE UP in world space!
            draw(ctx, CGFloat(w), CGFloat(h))
        }
        // Fix sRGB premultiplication so GPU .rgba8Unorm_srgb hardware decode yields exact linear-premultiplied RGB
        // (eliminates dark brown/blue halos on soft alpha-feathered terrain & pond edges).
        fixLinearPremulSRGB(&data)
        return data
    }

    private static func fixLinearPremulSRGB(_ data: inout [UInt8]) {
        func srgbToLin(_ c: Float) -> Float {
            c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4)
        }
        func linToSrgb(_ c: Float) -> Float {
            c <= 0.0031308 ? c * 12.92 : 1.055 * powf(c, 1.0 / 2.4) - 0.055
        }
        for i in stride(from: 0, to: data.count, by: 4) {
            let aByte = data[i + 3]
            if aByte == 0 || aByte == 255 { continue }
            let a = Float(aByte) / 255.0
            for ch in 0..<3 {
                let premulS = Float(data[i + ch]) / 255.0
                let straightS = min(1.0, premulS / a)
                let premulL = srgbToLin(straightS) * a
                data[i + ch] = UInt8(max(0, min(255, (linToSrgb(premulL) * 255.0).rounded())))
            }
        }
    }

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }

    private static func fillRadial(_ ctx: CGContext, center: CGPoint, r0: CGFloat, r1: CGFloat, colors: [CGColor], locs: [CGFloat]) {
        let cs = CGColorSpaceCreateDeviceRGB()
        if let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: r0, endCenter: center, endRadius: r1, options: [.drawsAfterEndLocation])
        }
    }

    private static func fillLinear(_ ctx: CGContext, start: CGPoint, end: CGPoint, colors: [CGColor], locs: [CGFloat]) {
        let cs = CGColorSpaceCreateDeviceRGB()
        if let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs) {
            ctx.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    private static func seedRand(_ s: inout UInt32) -> CGFloat {
        s = s &* 1664525 &+ 1013904223
        return CGFloat(s >> 8) / CGFloat(1 << 24)
    }

    // MARK: - VFX & Soft Shadows (64x64)

    static func renderGlowDot() -> [UInt8] {
        makeCanvas(w: 64, h: 64) { ctx, w, h in
            fillRadial(ctx, center: CGPoint(x: w / 2, y: h / 2), r0: 0, r1: w / 2,
                       colors: [rgba(1, 1, 1, 1), rgba(1, 1, 1, 0.45), rgba(1, 1, 1, 0)],
                       locs: [0.0, 0.4, 1.0])
        }
    }

    static func renderPuff() -> [UInt8] {
        makeCanvas(w: 64, h: 64) { ctx, w, h in
            let blobs: [(CGFloat, CGFloat, CGFloat)] = [
                (32, 32, 22), (22, 30, 15), (42, 34, 14), (30, 40, 14), (34, 24, 13)
            ]
            for (x, y, r) in blobs {
                fillRadial(ctx, center: CGPoint(x: x, y: y), r0: 0, r1: r,
                           colors: [rgba(1, 1, 1, 0.9), rgba(0.92, 0.95, 1, 0.35), rgba(1, 1, 1, 0)],
                           locs: [0, 0.55, 1])
            }
        }
    }

    static func renderClod() -> [UInt8] {
        makeCanvas(w: 64, h: 64) { ctx, _, _ in
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 16, y: 20))
            path.addLine(to: CGPoint(x: 34, y: 12))
            path.addLine(to: CGPoint(x: 52, y: 26))
            path.addLine(to: CGPoint(x: 46, y: 48))
            path.addLine(to: CGPoint(x: 24, y: 52))
            path.addLine(to: CGPoint(x: 12, y: 36))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.saveGState()
            ctx.clip()
            fillLinear(ctx, start: CGPoint(x: 12, y: 52), end: CGPoint(x: 52, y: 12),
                       colors: [rgba(1, 1, 1, 1), rgba(0.68, 0.68, 0.68, 1)], locs: [0, 1])
            ctx.restoreGState()
        }
    }

    static func renderRing() -> [UInt8] {
        makeCanvas(w: 128, h: 128) { ctx, w, h in
            ctx.setStrokeColor(rgba(1, 1, 1, 0.95))
            ctx.setLineWidth(6)
            ctx.strokeEllipse(in: CGRect(x: 10, y: 10, width: w - 20, height: h - 20))
            ctx.setStrokeColor(rgba(1, 1, 1, 0.35))
            ctx.setLineWidth(14)
            ctx.strokeEllipse(in: CGRect(x: 10, y: 10, width: w - 20, height: h - 20))
        }
    }

    static func renderShadow() -> [UInt8] {
        makeCanvas(w: 128, h: 64) { ctx, w, h in
            ctx.saveGState()
            ctx.translateBy(x: w / 2, y: h / 2)
            ctx.scaleBy(x: 1.0, y: 0.5)
            fillRadial(ctx, center: .zero, r0: 0, r1: w * 0.48,
                       colors: [rgba(0.02, 0.08, 0.03, 0.52), rgba(0.02, 0.08, 0.03, 0.22), rgba(0.02, 0.08, 0.03, 0)],
                       locs: [0, 0.55, 1])
            ctx.restoreGState()
        }
    }

    // MARK: - Sunlit Miniature Diorama Terrain & Shoreline Textures (256x112 — matches 204.8x87.5 cell aspect ratio)

    static let terrainW = 256
    static let terrainH = 112

    /// Uniform seamless sunlit emerald meadow tile with subtle dappled light, delicate grass tufts,
    /// and sparse daisies on only 2 of the 4 variants so terrain feels organic rather than tiled.
    static func renderGrassTile(variant: Int = 0) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            // Uniform emerald base across entire canvas so borders always meet invisibly
            ctx.setFillColor(rgba(0.20, 0.66, 0.20, 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            var rng: UInt32 = UInt32(0x13579 &+ variant &* 0x9E37)
            // Soft interior dappled sunlight & cool shade patches (kept clear of edges)
            for _ in 0..<7 {
                let x = 44 + seedRand(&rng) * (w - 88)
                let y = 26 + seedRand(&rng) * (h - 52)
                let r = 20 + seedRand(&rng) * 26
                let light = seedRand(&rng) > 0.45
                fillRadial(ctx, center: CGPoint(x: x, y: y), r0: 0, r1: r,
                           colors: [light ? rgba(0.38, 0.82, 0.26, 0.14) : rgba(0.08, 0.44, 0.12, 0.12),
                                    rgba(0.20, 0.66, 0.20, 0)],
                           locs: [0, 1])
            }
            // Varied grass blade tufts
            ctx.setLineCap(.round)
            let tuftCount = 12 + (variant & 1) * 4
            for _ in 0..<tuftCount {
                let bx = 18 + seedRand(&rng) * (w - 36)
                let by = 12 + seedRand(&rng) * (h - 24)
                let len = 4.5 + seedRand(&rng) * 5.0
                let lean = (seedRand(&rng) - 0.5) * 3.0
                ctx.setStrokeColor(seedRand(&rng) > 0.35 ? rgba(0.35, 0.78, 0.25, 0.38) : rgba(0.11, 0.48, 0.13, 0.32))
                ctx.setLineWidth(1.8)
                ctx.move(to: CGPoint(x: bx, y: by))
                ctx.addLine(to: CGPoint(x: bx - 2.6 + lean, y: by + len))
                ctx.move(to: CGPoint(x: bx + 2.2, y: by))
                ctx.addLine(to: CGPoint(x: bx + 4.4 + lean, y: by + len * 0.82))
                ctx.strokePath()
            }
            // Sparse round meadow daisies on only 2 of the 4 variants at varied positions
            if variant == 1 || variant == 3 {
                let daisyCount = (variant == 1) ? 2 : 1
                for _ in 0..<daisyCount {
                    let fx = 36 + seedRand(&rng) * (w - 72)
                    let fy = 20 + seedRand(&rng) * (h - 40)
                    let r: CGFloat = 2.8 + seedRand(&rng) * 1.4
                    ctx.setFillColor(rgba(1.0, 0.98, 0.88, 0.80))
                    ctx.fillEllipse(in: CGRect(x: fx - r, y: fy - r, width: r * 2, height: r * 2))
                    ctx.setFillColor(rgba(0.98, 0.78, 0.14, 0.95))
                    ctx.fillEllipse(in: CGRect(x: fx - r * 0.46, y: fy - r * 0.46, width: r * 0.92, height: r * 0.92))
                }
            }
        }
    }

    /// Transparent-margined 3D leafy berry-bush cluster overlay (drawn overlapping neighbors for organic hedgerows).
    static func renderUndergrowthOverlay(variant: Int = 0) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            var rng: UInt32 = UInt32(0x51A7B &+ variant &* 0x45D9)
            let padX: CGFloat = 14
            let padY: CGFloat = 10
            // Soft ground shadow bed beneath the bush cluster (fades softly inside margins)
            for _ in 0..<8 {
                let sx = padX + 26 + seedRand(&rng) * (w - (padX + 26) * 2)
                let sy = padY + 14 + seedRand(&rng) * (h - (padY + 14) * 2)
                let sr = 20 + seedRand(&rng) * 18
                fillRadial(ctx, center: CGPoint(x: sx, y: sy - 2), r0: 0, r1: sr,
                           colors: [rgba(0.03, 0.18, 0.04, 0.36), rgba(0.03, 0.18, 0.04, 0)],
                           locs: [0, 1])
            }
            // Round 3D glossy foliage puffs strictly inside transparent breathing margins (zero clipped edges!)
            let bushCount = 19 + (variant & 1) * 3
            for _ in 0..<bushCount {
                let r = 10 + seedRand(&rng) * 11
                let x = (padX + r) + seedRand(&rng) * max(1, w - 2 * (padX + r))
                let y = (padY + r) + seedRand(&rng) * max(1, h - 2 * (padY + r))
                ctx.setFillColor(rgba(0.03, 0.15, 0.04, 0.40))
                ctx.fillEllipse(in: CGRect(x: x - r + 1.5, y: y - r - 2.5, width: r * 2, height: r * 1.92))
                let shade = seedRand(&rng)
                let cHi = shade > 0.5 ? rgba(0.30, 0.78, 0.22, 1) : rgba(0.22, 0.66, 0.19, 1)
                let cLo = shade > 0.5 ? rgba(0.06, 0.34, 0.09, 1) : rgba(0.04, 0.26, 0.07, 1)
                ctx.saveGState()
                ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 1.96))
                ctx.clip()
                fillRadial(ctx, center: CGPoint(x: x - r * 0.30, y: y + r * 0.32), r0: 1, r1: r * 1.38,
                           colors: [cHi, cLo], locs: [0, 1])
                ctx.restoreGState()
            }
            // Tiny glossy wild berries scattered on top of the foliage
            for _ in 0..<9 {
                let bx = 36 + seedRand(&rng) * (w - 72)
                let by = 24 + seedRand(&rng) * (h - 48)
                let br: CGFloat = 2.6 + seedRand(&rng) * 1.2
                ctx.setFillColor(rgba(0.96, 0.32, 0.22, 0.95))
                ctx.fillEllipse(in: CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2))
                ctx.setFillColor(rgba(1.0, 0.88, 0.78, 0.88))
                ctx.fillEllipse(in: CGRect(x: bx - br * 0.5, y: by + br * 0.05, width: br * 0.8, height: br * 0.8))
            }
        }
    }

    /// Transparent-margined softly feathered warm sandstone gravel bed with naturally round 3D river stones.
    /// Zero hard rectangular inset box — adjacent gravel cells overlap into continuous organic stone paths.
    static func renderGravelOverlay(variant: Int = 0) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            var rng: UInt32 = UInt32(0x77119 &+ variant &* 0x6C07)
            // Softly feathered organic sandstone/earth bed (opaque interior extending into overlap band, zero hard corners)
            let bedBlobs: [(CGFloat, CGFloat, CGFloat)] = [
                (w * 0.50, h * 0.50, 72),
                (w * 0.25, h * 0.50, 56),
                (w * 0.75, h * 0.50, 56),
                (w * 0.16, h * 0.34, 42),
                (w * 0.16, h * 0.66, 42),
                (w * 0.84, h * 0.34, 42),
                (w * 0.84, h * 0.66, 42),
                (w * 0.38, h * 0.26, 44),
                (w * 0.62, h * 0.74, 44),
                (w * 0.62, h * 0.26, 44),
                (w * 0.38, h * 0.74, 44),
                (w * 0.50, h * 0.22, 42),
                (w * 0.50, h * 0.78, 42),
            ]
            for (bx, by, br) in bedBlobs {
                let ox = bx + (seedRand(&rng) - 0.5) * 6
                let oy = by + (seedRand(&rng) - 0.5) * 5
                let rad = br + (seedRand(&rng) - 0.5) * 6
                fillRadial(ctx, center: CGPoint(x: ox, y: oy), r0: rad * 0.45, r1: rad,
                           colors: [rgba(0.55, 0.44, 0.30, 1.0),
                                    rgba(0.55, 0.44, 0.30, 0.92),
                                    rgba(0.55, 0.44, 0.30, 0.0)],
                           locs: [0, 0.68, 1.0])
            }
            // Extra soft sandstone speckle texture inside the dirt bed
            for _ in 0..<24 {
                let sx = 34 + seedRand(&rng) * (w - 68)
                let sy = 18 + seedRand(&rng) * (h - 36)
                let sr = 2.0 + seedRand(&rng) * 3.0
                ctx.setFillColor(seedRand(&rng) > 0.5 ? rgba(0.68, 0.56, 0.39, 0.38) : rgba(0.32, 0.24, 0.14, 0.32))
                ctx.fillEllipse(in: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2))
            }
            // Naturally round 3D sculpted river pebbles kept strictly inside transparent margin (zero clipping!)
            let padX: CGFloat = 18
            let padY: CGFloat = 14
            let stoneCount = 26 + (variant & 1) * 4
            for _ in 0..<stoneCount {
                let rx = 5.5 + seedRand(&rng) * 6.5
                let ry = rx * (0.78 + seedRand(&rng) * 0.28)
                let x = (padX + rx) + seedRand(&rng) * max(1, w - 2 * (padX + rx))
                let y = (padY + ry) + seedRand(&rng) * max(1, h - 2 * (padY + ry))
                ctx.setFillColor(rgba(0.16, 0.11, 0.06, 0.42))
                ctx.fillEllipse(in: CGRect(x: x - rx + 1.2, y: y - ry - 1.8, width: rx * 2, height: ry * 2))
                let warm = seedRand(&rng)
                let hi = warm > 0.55 ? rgba(0.88, 0.82, 0.72, 1) : (warm > 0.25 ? rgba(0.76, 0.73, 0.69, 1) : rgba(0.82, 0.76, 0.64, 1))
                let lo = warm > 0.55 ? rgba(0.50, 0.42, 0.32, 1) : (warm > 0.25 ? rgba(0.40, 0.38, 0.36, 1) : rgba(0.45, 0.38, 0.29, 1))
                ctx.saveGState()
                ctx.addEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
                ctx.clip()
                fillRadial(ctx, center: CGPoint(x: x - rx * 0.30, y: y + ry * 0.30), r0: 0.8, r1: max(rx, ry) * 1.42,
                           colors: [hi, lo], locs: [0, 1])
                ctx.restoreGState()
            }
        }
    }

    /// Transparent-margined thorny olive gorse clumps & purple/gold blooms (zero clipping, varied seeds).
    static func renderScrubOverlay(variant: Int = 0) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            var rng: UInt32 = UInt32(0x3F2BC &+ variant &* 0x7A53)
            let padX: CGFloat = 18
            let padY: CGFloat = 14
            let clumpCount = 11 + (variant & 1) * 2
            for _ in 0..<clumpCount {
                let r = 10 + seedRand(&rng) * 8.5
                let x = (padX + r) + seedRand(&rng) * max(1, w - 2 * (padX + r))
                let y = (padY + r) + seedRand(&rng) * max(1, h - 2 * (padY + r))
                ctx.setFillColor(rgba(0.05, 0.11, 0.03, 0.40))
                ctx.fillEllipse(in: CGRect(x: x - r + 1.5, y: y - r * 0.9 - 2.0, width: r * 2, height: r * 1.75))
                ctx.setStrokeColor(rgba(0.22, 0.36, 0.11, 1))
                ctx.setLineWidth(3.0)
                ctx.setLineCap(.round)
                for k in 0..<7 {
                    let a = CGFloat(k) * (CGFloat.pi * 2 / 7) + seedRand(&rng) * 0.35
                    ctx.move(to: CGPoint(x: x, y: y))
                    ctx.addLine(to: CGPoint(x: x + cos(a) * r, y: y + sin(a) * r * 0.94))
                }
                ctx.strokePath()
                ctx.saveGState()
                ctx.addEllipse(in: CGRect(x: x - r * 0.72, y: y - r * 0.72, width: r * 1.44, height: r * 1.44))
                ctx.clip()
                fillRadial(ctx, center: CGPoint(x: x - 2.5, y: y + 3), r0: 1, r1: r * 0.80,
                           colors: [rgba(0.48, 0.58, 0.18, 0.96), rgba(0.18, 0.28, 0.08, 0.96)], locs: [0, 1])
                ctx.restoreGState()
                let isPurple = seedRand(&rng) > 0.45
                ctx.setFillColor(isPurple ? rgba(0.76, 0.34, 0.88, 0.95) : rgba(0.98, 0.84, 0.18, 0.95))
                ctx.fillEllipse(in: CGRect(x: x - 4.0, y: y + 1.5, width: 8.0, height: 7.4))
                ctx.setFillColor(rgba(1, 1, 1, 0.60))
                ctx.fillEllipse(in: CGRect(x: x - 2.0, y: y + 4.8, width: 3.0, height: 2.2))
            }
        }
    }

    /// Transparent-margined softly feathered turquoise-teal marsh pond + round 3D lily pads.
    static func renderMarshOverlay(variant: Int = 0) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            var rng: UInt32 = UInt32(0x8831A &+ variant &* 0x52C1)
            // Soft organic water blobs (uniform teal color with alpha-only feathering so adjacent cells merge invisibly)
            let bankBlobs: [(CGFloat, CGFloat, CGFloat)] = [
                (w * 0.50, h * 0.50, 66),
                (w * 0.28, h * 0.50, 48),
                (w * 0.72, h * 0.50, 48),
                (w * 0.18, h * 0.50, 44),
                (w * 0.82, h * 0.50, 44),
                (w * 0.38, h * 0.36, 38),
                (w * 0.62, h * 0.64, 38),
                (w * 0.62, h * 0.36, 38),
                (w * 0.38, h * 0.64, 38),
            ]
            // Feathered luminous turquoise-teal lagoon water (uniform color, alpha-only edge so neighbors fuse invisibly)
            for (bx, by, br) in bankBlobs {
                fillRadial(ctx, center: CGPoint(x: bx, y: by), r0: br * 0.40, r1: br * 0.96,
                           colors: [rgba(0.06, 0.46, 0.56, 1.0),
                                    rgba(0.06, 0.46, 0.56, 0.92),
                                    rgba(0.06, 0.46, 0.56, 0.0)],
                           locs: [0, 0.66, 1.0])
            }
            // Delicate round ripple rings
            ctx.setStrokeColor(rgba(0.50, 0.94, 0.98, 0.30))
            ctx.setLineWidth(2.0)
            let r1x = 52 + seedRand(&rng) * 32
            let r1y = 26 + seedRand(&rng) * 20
            ctx.strokeEllipse(in: CGRect(x: r1x, y: r1y, width: 52, height: 34))
            let r2x = 126 + seedRand(&rng) * 32
            let r2y = 42 + seedRand(&rng) * 18
            ctx.strokeEllipse(in: CGRect(x: r2x, y: r2y, width: 46, height: 30))

            // Charming naturally round 3D lily pads with notch & occasional lotus blossom
            let padOffsets: [(CGFloat, CGFloat, CGFloat, Bool)] = [
                (82 + (seedRand(&rng) - 0.5) * 34, 62 + (seedRand(&rng) - 0.5) * 20, 14 + seedRand(&rng) * 4, variant % 2 == 0),
                (172 + (seedRand(&rng) - 0.5) * 34, 44 + (seedRand(&rng) - 0.5) * 20, 16 + seedRand(&rng) * 4, variant == 1),
            ]
            for (px, py, r, hasFlower) in padOffsets {
                ctx.setFillColor(rgba(0.02, 0.14, 0.16, 0.45))
                ctx.fillEllipse(in: CGRect(x: px - r + 1.5, y: py - r - 2.0, width: r * 2, height: r * 2))
                let notchAngle = seedRand(&rng) * CGFloat.pi * 2
                let p = CGMutablePath()
                p.move(to: CGPoint(x: px, y: py))
                p.addArc(center: CGPoint(x: px, y: py), radius: r, startAngle: notchAngle + 0.28, endAngle: notchAngle + CGFloat.pi * 2 - 0.18, clockwise: false)
                p.closeSubpath()
                ctx.saveGState()
                ctx.addPath(p)
                ctx.clip()
                fillRadial(ctx, center: CGPoint(x: px - r * 0.26, y: py + r * 0.28), r0: 1, r1: r * 1.28,
                           colors: [rgba(0.34, 0.82, 0.28, 1), rgba(0.10, 0.44, 0.18, 1)], locs: [0, 1])
                ctx.restoreGState()
                if hasFlower {
                    ctx.setFillColor(rgba(0.98, 0.58, 0.78, 1))
                    ctx.fillEllipse(in: CGRect(x: px - 5.2, y: py - 2.2, width: 10.4, height: 10.0))
                    ctx.setFillColor(rgba(1, 0.92, 0.35, 1))
                    ctx.fillEllipse(in: CGRect(x: px - 2.3, y: py + 0.7, width: 4.6, height: 4.4))
                }
            }
        }
    }

    /// Soft interior gravel bed connector used as a seamless bridge between adjacent gravel cells.
    static func renderGravelFill() -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            ctx.saveGState()
            ctx.translateBy(x: w * 0.5, y: h * 0.5)
            ctx.scaleBy(x: 1.0, y: h / w)
            fillRadial(ctx, center: .zero, r0: w * 0.20, r1: w * 0.48,
                       colors: [rgba(0.55, 0.44, 0.30, 1.0),
                                rgba(0.55, 0.44, 0.30, 0.92),
                                rgba(0.55, 0.44, 0.30, 0.0)],
                       locs: [0, 0.66, 1.0])
            ctx.restoreGState()
        }
    }

    /// Soft interior marsh water fill used as a seamless bridge centered between adjacent marsh cells.
    static func renderMarshFill() -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            ctx.saveGState()
            ctx.translateBy(x: w * 0.5, y: h * 0.5)
            ctx.scaleBy(x: 1.0, y: h / w)
            fillRadial(ctx, center: .zero, r0: w * 0.30, r1: w * 0.48,
                       colors: [rgba(0.06, 0.46, 0.56, 1.0),
                                rgba(0.06, 0.46, 0.56, 0.92),
                                rgba(0.06, 0.46, 0.56, 0.0)],
                       locs: [0, 0.66, 1.0])
            ctx.restoreGState()
        }
    }

    /// Rounded sandy-beach & ocean-foam corner mask (256x112, uniform visual sand/foam thickness matching straight edges).
    /// index: 0=NW, 1=NE, 2=SW, 3=SE. Cuts outer corner to transparent so animated Metal ocean shines through.
    static func renderShoreCorner(index: Int) -> [UInt8] {
        let w = CGFloat(terrainW), h = CGFloat(terrainH)
        let cx: CGFloat = (index == 0 || index == 2) ? w : 0
        let cy: CGFloat = (index == 0 || index == 1) ? 0 : h
        return makeCanvas(w: terrainW, h: terrainH) { ctx, fw, fh in
            let foamBand: CGFloat = 7
            let sandBand: CGFloat = 22
            // 1. Soft white ocean foam halo matching straight edge thickness
            ctx.setFillColor(rgba(0.90, 0.98, 1.0, 0.88))
            ctx.fillEllipse(in: CGRect(x: cx - fw, y: cy - fh, width: fw * 2, height: fh * 2))
            // 2. Warm sunlit sandy beach rim
            let srx = fw - foamBand
            let sry = fh - foamBand
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: cx - srx, y: cy - sry, width: srx * 2, height: sry * 2))
            ctx.clip()
            ctx.setFillColor(rgba(0.94, 0.85, 0.60, 1))
            ctx.fill(CGRect(x: 0, y: 0, width: fw, height: fh))
            // Subtle darker wet-sand inner shading rim
            ctx.setStrokeColor(rgba(0.76, 0.63, 0.37, 0.65))
            ctx.setLineWidth(10)
            let grx = fw - sandBand
            let gry = fh - sandBand
            ctx.strokeEllipse(in: CGRect(x: cx - grx, y: cy - gry, width: grx * 2, height: gry * 2))
            ctx.restoreGState()
            // 3. Seamless uniform meadow grass interior matching hr_grass_0..3 identically
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: cx - grx, y: cy - gry, width: grx * 2, height: gry * 2))
            ctx.clip()
            ctx.setFillColor(rgba(0.20, 0.66, 0.20, 1))
            ctx.fill(CGRect(x: 0, y: 0, width: fw, height: fh))
            ctx.restoreGState()
        }
    }

    /// Straight sandy beach & foam rim overlay (256x112, exact same 7px foam + 15px sand thickness as corners).
    /// index: 0=North/top, 1=South/bottom, 2=West/left, 3=East/right.
    static func renderShoreMaskAlpha(index: Int) -> [UInt8] {
        makeCanvas(w: terrainW, h: terrainH) { ctx, w, h in
            let foam: CGFloat = 7
            let sand: CGFloat = 22
            let feather: CGFloat = 27
            let cFoam = rgba(0.90, 0.98, 1.0, 0.96)
            let cSandHi = rgba(0.94, 0.85, 0.60, 1.0)
            let cSandLo = rgba(0.76, 0.63, 0.37, 0.92)
            let cClear = rgba(0.20, 0.66, 0.20, 0.0)
            switch index {
            case 0: // North edge meets sea at TOP (y = h)
                ctx.setFillColor(cFoam)
                ctx.fill(CGRect(x: 0, y: h - foam, width: w, height: foam))
                fillLinear(ctx, start: CGPoint(x: 0, y: h - foam), end: CGPoint(x: 0, y: h - feather),
                           colors: [cSandHi, cSandLo, cClear], locs: [0, (sand - foam) / (feather - foam), 1])
            case 1: // South edge meets sea at BOTTOM (y = 0)
                ctx.setFillColor(cFoam)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: foam))
                fillLinear(ctx, start: CGPoint(x: 0, y: foam), end: CGPoint(x: 0, y: feather),
                           colors: [cSandHi, cSandLo, cClear], locs: [0, (sand - foam) / (feather - foam), 1])
            case 2: // West edge meets sea at LEFT (x = 0)
                ctx.setFillColor(cFoam)
                ctx.fill(CGRect(x: 0, y: 0, width: foam, height: h))
                fillLinear(ctx, start: CGPoint(x: foam, y: 0), end: CGPoint(x: feather, y: 0),
                           colors: [cSandHi, cSandLo, cClear], locs: [0, (sand - foam) / (feather - foam), 1])
            default: // East edge meets sea at RIGHT (x = w)
                ctx.setFillColor(cFoam)
                ctx.fill(CGRect(x: w - foam, y: 0, width: foam, height: h))
                fillLinear(ctx, start: CGPoint(x: w - foam, y: 0), end: CGPoint(x: w - feather, y: 0),
                           colors: [cSandHi, cSandLo, cClear], locs: [0, (sand - foam) / (feather - foam), 1])
            }
        }
    }

    // MARK: - 3-Stage Earthen Pits (128x128)

    static func renderHole(depth: Int) -> [UInt8] {
        makeCanvas(w: 128, h: 128) { ctx, w, h in
            let cx = w / 2, cy = h / 2
            let rx: CGFloat = depth == 0 ? 30 : (depth == 1 ? 42 : 52)
            let ry: CGFloat = depth == 0 ? 22 : (depth == 1 ? 30 : 38)
            // Outer terracotta crumbled dirt rim
            fillRadial(ctx, center: CGPoint(x: cx, y: cy), r0: rx * 0.5, r1: rx * 1.18,
                       colors: [rgba(0.54, 0.36, 0.18, 1), rgba(0.38, 0.24, 0.11, 0.92), rgba(0.28, 0.18, 0.08, 0)],
                       locs: [0, 0.65, 1])
            // Inner recessed earth lip
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
            ctx.clip()
            let innerTop = depth == 0 ? rgba(0.32, 0.20, 0.10, 1) : (depth == 1 ? rgba(0.18, 0.11, 0.05, 1) : rgba(0.05, 0.03, 0.02, 1))
            let innerBot = depth == 0 ? rgba(0.58, 0.40, 0.22, 1) : (depth == 1 ? rgba(0.36, 0.22, 0.11, 1) : rgba(0.18, 0.11, 0.05, 1))
            fillLinear(ctx, start: CGPoint(x: cx, y: cy + ry), end: CGPoint(x: cx, y: cy - ry),
                       colors: [innerTop, innerBot], locs: [0, 1])
            if depth == 2 {
                // Deep dark void core
                fillRadial(ctx, center: CGPoint(x: cx, y: cy - 3), r0: 4, r1: rx * 0.85,
                           colors: [rgba(0.01, 0.01, 0.02, 1), rgba(0.04, 0.02, 0.01, 1), rgba(0.18, 0.10, 0.05, 0.85)],
                           locs: [0, 0.65, 1])
            }
            ctx.restoreGState()
            // Rim highlight along south lip (top-left sunlight)
            ctx.setStrokeColor(rgba(0.84, 0.62, 0.36, 0.55))
            ctx.setLineWidth(3.5)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: rx * 0.96, startAngle: CGFloat.pi * 1.12, endAngle: CGFloat.pi * 1.88, clockwise: false)
            ctx.strokePath()
        }
    }

    // MARK: - Hero 3D Glossy Meanies (128x128 body tinted by stage + opaque eyes/mouth overlay)

    static func renderMeanieBody() -> [UInt8] {
        makeCanvas(w: 128, h: 128) { ctx, w, h in
            let cx = w / 2, cy = h / 2 - 2
            let r: CGFloat = 46
            // Cute nubby little feet at bottom
            ctx.setFillColor(rgba(0.75, 0.75, 0.75, 1))
            ctx.fillEllipse(in: CGRect(x: cx - 30, y: cy - r - 2, width: 22, height: 14))
            ctx.fillEllipse(in: CGRect(x: cx + 8, y: cy - r - 2, width: 22, height: 14))
            // Glossy sphere body (pure white/light-grey so stage colour tint stays vivid!)
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r * 0.94, width: r * 2, height: r * 1.92))
            ctx.clip()
            fillRadial(ctx, center: CGPoint(x: cx - 15, y: cy + 18), r0: 4, r1: r * 1.38,
                       colors: [rgba(1, 1, 1, 1), rgba(0.88, 0.88, 0.90, 1), rgba(0.46, 0.46, 0.52, 1)],
                       locs: [0, 0.58, 1])
            ctx.restoreGState()
            // Subtle dark rim outline for crisp readability against meadow grass
            ctx.setStrokeColor(rgba(0.12, 0.12, 0.18, 0.75))
            ctx.setLineWidth(3.5)
            ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r * 0.94, width: r * 2, height: r * 1.92))
        }
    }

    /// Facing: 0=Down, 1=Left, 2=Up, 3=Right
    static func renderMeanieEyes(facing: Int) -> [UInt8] {
        makeCanvas(w: 128, h: 128) { ctx, w, h in
            let cx = w / 2, cy = h / 2 + 4
            // Crisp untinted glossy specular sheen on upper-left dome
            ctx.setFillColor(rgba(1, 1, 1, 0.42))
            ctx.fillEllipse(in: CGRect(x: cx - 28, y: cy + 16, width: 22, height: 11))
            let ox: CGFloat = (facing == 1) ? -14 : ((facing == 3) ? 14 : 0)
            let oy: CGFloat = (facing == 0) ? -4 : ((facing == 2) ? 12 : 2)
            // Left & right expressive cartoon eyes
            let eyes: [CGFloat] = [-16, 16]
            for ex in eyes {
                let er = CGRect(x: cx + ox + ex - 10, y: cy + oy - 11, width: 20, height: 22)
                ctx.setFillColor(rgba(0.98, 0.99, 1.0, 1))
                ctx.fillEllipse(in: er)
                ctx.setStrokeColor(rgba(0.12, 0.14, 0.24, 0.75))
                ctx.setLineWidth(2.0)
                ctx.strokeEllipse(in: er)
                // Pupil shifted along facing vector
                let px = cx + ox + ex + (facing == 1 ? -4 : (facing == 3 ? 4 : 0)) - 5
                let py = cy + oy + (facing == 0 ? -4 : (facing == 2 ? 4 : -1)) - 5
                ctx.setFillColor(rgba(0.12, 0.26, 0.92, 1))
                ctx.fillEllipse(in: CGRect(x: px, y: py, width: 10, height: 10))
                ctx.setFillColor(rgba(1, 1, 1, 0.95))
                ctx.fillEllipse(in: CGRect(x: px + 2, y: py + 5.5, width: 3.5, height: 3.5))
            }
            // Cheeky red open mouth (hidden/tiny when facing away Up)
            if facing != 2 {
                let mx = cx + ox - 9
                let my = cy + oy - 28
                ctx.setFillColor(rgba(0.86, 0.12, 0.16, 1))
                ctx.fillEllipse(in: CGRect(x: mx, y: my, width: 18, height: 13))
                ctx.setStrokeColor(rgba(0.28, 0.04, 0.04, 0.85))
                ctx.setLineWidth(2.0)
                ctx.strokeEllipse(in: CGRect(x: mx, y: my, width: 18, height: 13))
            }
        }
    }

    // MARK: - Hero 3D JCB 3CX Excavator-Loader (192x192, all 4 facing directions + articulated attachments)

    /// Draws the complete 3D-shaded JCB 3CX for facing `dir` (0=Down, 1=Left, 2=Up, 3=Right),
    /// with independent `shovelDown` and `hoeDown` poses so every angle is seamlessly connected!
    static func renderJCBComposite(dir: Int, shovelDown: Bool, hoeDown: Bool) -> [UInt8] {
        makeCanvas(w: 224, h: 192) { ctx, w, h in
            ctx.saveGState()
            if dir == 1 {
                // Mirror facing=3 (Right) horizontally for guaranteed symmetrical Left view
                ctx.translateBy(x: w, y: 0)
                ctx.scaleBy(x: -1, y: 1)
                drawJCBSideView(ctx: ctx, w: w, h: h, shovelDown: shovelDown, hoeDown: hoeDown)
            } else if dir == 3 {
                drawJCBSideView(ctx: ctx, w: w, h: h, shovelDown: shovelDown, hoeDown: hoeDown)
            } else if dir == 0 {
                drawJCBFrontBackView(ctx: ctx, w: w, h: h, isFront: true, shovelDown: shovelDown, hoeDown: hoeDown)
            } else {
                drawJCBFrontBackView(ctx: ctx, w: w, h: h, isFront: false, shovelDown: shovelDown, hoeDown: hoeDown)
            }
            ctx.restoreGState()
        }
    }

    private static func drawJCBSideView(ctx: CGContext, w: CGFloat, h: CGFloat, shovelDown: Bool, hoeDown: Bool) {
        let jcbHi = rgba(1.0, 0.90, 0.16, 1)
        let jcbMid = rgba(0.96, 0.72, 0.04, 1)
        let jcbDark = rgba(0.70, 0.46, 0.02, 1)
        let steelHi = rgba(0.84, 0.88, 0.92, 1)
        let steelDark = rgba(0.32, 0.36, 0.42, 1)
        let darkOutline = rgba(0.14, 0.10, 0.04, 0.92)

        // 1. Rear Backhoe Boom (articulated left side of JCB)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let pivot = CGPoint(x: 68, y: 66)
        let knee = hoeDown ? CGPoint(x: 34, y: 112) : CGPoint(x: 38, y: 132)
        let tip = hoeDown ? CGPoint(x: 18, y: 38) : CGPoint(x: 24, y: 78)
        // Boom arm dark outline then yellow core
        ctx.setStrokeColor(darkOutline); ctx.setLineWidth(18)
        ctx.move(to: pivot); ctx.addLine(to: knee); ctx.addLine(to: tip); ctx.strokePath()
        ctx.setStrokeColor(jcbMid); ctx.setLineWidth(12)
        ctx.move(to: pivot); ctx.addLine(to: knee); ctx.addLine(to: tip); ctx.strokePath()
        ctx.setStrokeColor(jcbHi); ctx.setLineWidth(4)
        ctx.move(to: CGPoint(x: pivot.x, y: pivot.y + 3))
        ctx.addLine(to: CGPoint(x: knee.x, y: knee.y + 3))
        ctx.addLine(to: CGPoint(x: tip.x + 2, y: tip.y + 2))
        ctx.strokePath()
        // Chrome hydraulic cylinder
        ctx.setStrokeColor(steelHi); ctx.setLineWidth(4.5)
        ctx.move(to: CGPoint(x: 56, y: 80)); ctx.addLine(to: CGPoint(x: knee.x + 8, y: knee.y - 16)); ctx.strokePath()
        // Backhoe claw bucket
        let bPath = CGMutablePath()
        if hoeDown {
            bPath.move(to: CGPoint(x: tip.x + 8, y: tip.y + 8))
            bPath.addLine(to: CGPoint(x: tip.x - 14, y: tip.y + 4))
            bPath.addLine(to: CGPoint(x: tip.x - 10, y: tip.y - 18))
            bPath.addLine(to: CGPoint(x: tip.x + 12, y: tip.y - 12))
            bPath.closeSubpath()
        } else {
            bPath.move(to: CGPoint(x: tip.x + 6, y: tip.y + 6))
            bPath.addLine(to: CGPoint(x: tip.x - 16, y: tip.y - 4))
            bPath.addLine(to: CGPoint(x: tip.x - 6, y: tip.y - 22))
            bPath.addLine(to: CGPoint(x: tip.x + 12, y: tip.y - 10))
            bPath.closeSubpath()
        }
        ctx.addPath(bPath)
        ctx.setFillColor(rgba(0.22, 0.24, 0.28, 1)); ctx.fillPath()
        ctx.addPath(bPath)
        ctx.setStrokeColor(rgba(0.92, 0.20, 0.16, 1)); ctx.setLineWidth(2.5); ctx.strokePath()
        ctx.restoreGState()

        // 2. Front Loader Arms & Bucket (right side of JCB)
        ctx.saveGState()
        let fPivot = CGPoint(x: 118, y: 92)
        let fWrist = shovelDown ? CGPoint(x: 184, y: 46) : CGPoint(x: 184, y: 78)
        ctx.setLineCap(.round)
        ctx.setStrokeColor(darkOutline); ctx.setLineWidth(14)
        ctx.move(to: fPivot); ctx.addLine(to: fWrist); ctx.strokePath()
        ctx.setStrokeColor(jcbMid); ctx.setLineWidth(9)
        ctx.move(to: fPivot); ctx.addLine(to: fWrist); ctx.strokePath()
        // Red-tipped curved loader shovel bucket
        let sPath = CGMutablePath()
        if shovelDown {
            sPath.move(to: CGPoint(x: fWrist.x - 2, y: fWrist.y + 20))
            sPath.addLine(to: CGPoint(x: fWrist.x + 28, y: fWrist.y - 4))
            sPath.addLine(to: CGPoint(x: fWrist.x + 24, y: fWrist.y - 20))
            sPath.addLine(to: CGPoint(x: fWrist.x - 10, y: fWrist.y - 16))
            sPath.closeSubpath()
        } else {
            sPath.move(to: CGPoint(x: fWrist.x - 6, y: fWrist.y + 22))
            sPath.addLine(to: CGPoint(x: fWrist.x + 28, y: fWrist.y + 6))
            sPath.addLine(to: CGPoint(x: fWrist.x + 24, y: fWrist.y - 10))
            sPath.addLine(to: CGPoint(x: fWrist.x - 10, y: fWrist.y - 8))
            sPath.closeSubpath()
        }
        ctx.saveGState()
        ctx.addPath(sPath); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: fWrist.x, y: fWrist.y + 22), end: CGPoint(x: fWrist.x, y: fWrist.y - 20),
                   colors: [steelHi, steelDark], locs: [0, 1])
        ctx.restoreGState()
        ctx.addPath(sPath); ctx.setStrokeColor(rgba(0.92, 0.16, 0.14, 1)); ctx.setLineWidth(3.0); ctx.strokePath()
        ctx.restoreGState()

        // 3. Engine Bonnet & Main Chassis Body
        let bonnet = CGPath(roundedRect: CGRect(x: 108, y: 56, width: 58, height: 42), cornerWidth: 9, cornerHeight: 9, transform: nil)
        ctx.saveGState(); ctx.addPath(bonnet); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: 110, y: 98), end: CGPoint(x: 164, y: 56),
                   colors: [jcbHi, jcbMid, jcbDark], locs: [0, 0.55, 1])
        ctx.restoreGState()
        ctx.addPath(bonnet); ctx.setStrokeColor(darkOutline); ctx.setLineWidth(3); ctx.strokePath()

        // Black radiator grille on nose
        ctx.setFillColor(rgba(0.14, 0.15, 0.18, 1))
        ctx.fill(CGRect(x: 158, y: 62, width: 6, height: 28))

        // Chrome exhaust stack
        ctx.setFillColor(steelHi)
        ctx.fill(CGRect(x: 136, y: 96, width: 6, height: 34))
        ctx.setStrokeColor(darkOutline); ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 136, y: 96, width: 6, height: 34))

        // 4. Lower Frame Base
        let chassis = CGPath(roundedRect: CGRect(x: 62, y: 48, width: 102, height: 20), cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.saveGState(); ctx.addPath(chassis); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: 62, y: 68), end: CGPoint(x: 62, y: 48), colors: [jcbMid, jcbDark], locs: [0, 1])
        ctx.restoreGState()
        ctx.addPath(chassis); ctx.setStrokeColor(darkOutline); ctx.setLineWidth(2.8); ctx.strokePath()

        // 5. Glazed ROPS Cab + Cute Operator Inside
        let cabRect = CGRect(x: 64, y: 72, width: 54, height: 64)
        let cabPath = CGPath(roundedRect: cabRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.saveGState(); ctx.addPath(cabPath); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: 64, y: 136), end: CGPoint(x: 118, y: 72),
                   colors: [rgba(0.76, 0.92, 1.0, 0.88), rgba(0.26, 0.50, 0.72, 0.85)], locs: [0, 1])
        // Cute operator silhouette + yellow hard hat
        ctx.setFillColor(rgba(0.18, 0.34, 0.78, 1))
        ctx.fillRoundedRect(in: CGRect(x: 78, y: 76, width: 18, height: 28), radius: 5)
        ctx.setFillColor(rgba(0.98, 0.78, 0.64, 1))
        ctx.fillEllipse(in: CGRect(x: 80, y: 102, width: 16, height: 15))
        ctx.setFillColor(rgba(1.0, 0.88, 0.14, 1))
        ctx.fillEllipse(in: CGRect(x: 78, y: 111, width: 20, height: 10))
        // Diagonal glass reflection
        ctx.setFillColor(rgba(1, 1, 1, 0.32))
        ctx.move(to: CGPoint(x: 70, y: 136)); ctx.addLine(to: CGPoint(x: 92, y: 136))
        ctx.addLine(to: CGPoint(x: 72, y: 72)); ctx.addLine(to: CGPoint(x: 62, y: 72)); ctx.closePath(); ctx.fillPath()
        ctx.restoreGState()
        // Crisp white ROPS rollcage frame (iconic 1984 BBC JCB silhouette!)
        ctx.addPath(cabPath); ctx.setStrokeColor(rgba(0.97, 0.98, 1.0, 1)); ctx.setLineWidth(5.5); ctx.strokePath()
        ctx.setStrokeColor(rgba(0.97, 0.98, 1.0, 1)); ctx.setLineWidth(4.5)
        ctx.move(to: CGPoint(x: 92, y: 72)); ctx.addLine(to: CGPoint(x: 92, y: 136)); ctx.strokePath()
        // Amber roof beacon
        ctx.setFillColor(rgba(1.0, 0.62, 0.08, 1))
        ctx.fillEllipse(in: CGRect(x: 86, y: 136, width: 12, height: 11))
        ctx.setFillColor(rgba(1.0, 0.94, 0.65, 1))
        ctx.fillEllipse(in: CGRect(x: 89, y: 141, width: 5, height: 4))

        // 6. Iconic Heavy Tires with Red Wheel Hubs (large rear, smaller front)
        drawWheel(ctx: ctx, cx: 88, cy: 48, outerR: 28, hubR: 12)
        drawWheel(ctx: ctx, cx: 148, cy: 40, outerR: 20, hubR: 8.5)
    }

    private static func drawJCBFrontBackView(ctx: CGContext, w: CGFloat, h: CGFloat, isFront: Bool, shovelDown: Bool, hoeDown: Bool) {
        let jcbHi = rgba(1.0, 0.90, 0.16, 1)
        let jcbMid = rgba(0.96, 0.72, 0.04, 1)
        let jcbDark = rgba(0.70, 0.46, 0.02, 1)
        let darkOutline = rgba(0.14, 0.10, 0.04, 0.92)
        let cx = w / 2

        // Wide treaded tires on both sides
        for sx in [-46.0, 46.0] {
            let tr = CGRect(x: cx + CGFloat(sx) - 14, y: 34, width: 28, height: 64)
            ctx.setFillColor(rgba(0.12, 0.13, 0.16, 1))
            ctx.fillRoundedRect(in: tr, radius: 9)
            ctx.setFillColor(rgba(0.86, 0.16, 0.12, 1))
            ctx.fillRoundedRect(in: tr.insetBy(dx: 7, dy: 20), radius: 3)
        }

        // Main wide yellow body
        let body = CGPath(roundedRect: CGRect(x: cx - 38, y: 42, width: 76, height: 74), cornerWidth: 12, cornerHeight: 12, transform: nil)
        ctx.saveGState(); ctx.addPath(body); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: cx, y: 116), end: CGPoint(x: cx, y: 42), colors: [jcbHi, jcbMid, jcbDark], locs: [0, 0.6, 1])
        ctx.restoreGState()
        ctx.addPath(body); ctx.setStrokeColor(darkOutline); ctx.setLineWidth(3); ctx.strokePath()

        // ROPS cab roof + glass
        let cab = CGRect(x: cx - 30, y: 78, width: 60, height: 56)
        let cabPath = CGPath(roundedRect: cab, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.saveGState(); ctx.addPath(cabPath); ctx.clip()
        fillLinear(ctx, start: CGPoint(x: cx - 30, y: 134), end: CGPoint(x: cx + 30, y: 78),
                   colors: [rgba(0.76, 0.92, 1.0, 0.9), rgba(0.24, 0.48, 0.72, 0.9)], locs: [0, 1])
        if isFront {
            // Operator head + yellow hard hat
            ctx.setFillColor(rgba(0.98, 0.78, 0.64, 1))
            ctx.fillEllipse(in: CGRect(x: cx - 9, y: 92, width: 18, height: 18))
            ctx.setFillColor(rgba(1.0, 0.88, 0.14, 1))
            ctx.fillEllipse(in: CGRect(x: cx - 12, y: 103, width: 24, height: 11))
        }
        ctx.restoreGState()
        ctx.addPath(cabPath); ctx.setStrokeColor(rgba(0.97, 0.98, 1.0, 1)); ctx.setLineWidth(5); ctx.strokePath()

        // Amber beacon on roof
        ctx.setFillColor(rgba(1.0, 0.62, 0.08, 1))
        ctx.fillEllipse(in: CGRect(x: cx - 7, y: 134, width: 14, height: 12))

        if isFront {
            // Front wide shovel bucket (red rim edge)
            let by: CGFloat = shovelDown ? 18 : 42
            let sRect = CGRect(x: cx - 48, y: by, width: 96, height: 26)
            ctx.setFillColor(rgba(0.36, 0.40, 0.46, 1))
            ctx.fillRoundedRect(in: sRect, radius: 5)
            ctx.setStrokeColor(rgba(0.92, 0.16, 0.14, 1)); ctx.setLineWidth(3)
            ctx.stroke(sRect.insetBy(dx: 1, dy: 1))
            // Headlights
            ctx.setFillColor(rgba(1, 0.96, 0.78, 1))
            ctx.fillEllipse(in: CGRect(x: cx - 28, y: 66, width: 11, height: 11))
            ctx.fillEllipse(in: CGRect(x: cx + 17, y: 66, width: 11, height: 11))
        } else {
            // Rear boom arm centered vertically
            let armTop: CGFloat = hoeDown ? 164 : 148
            ctx.setFillColor(jcbMid)
            ctx.fillRoundedRect(in: CGRect(x: cx - 11, y: 58, width: 22, height: armTop - 58), radius: 6)
            ctx.setStrokeColor(darkOutline); ctx.setLineWidth(2.8)
            ctx.stroke(CGRect(x: cx - 11, y: 58, width: 22, height: armTop - 58))
            // Rear bucket claw
            let br = CGRect(x: cx - 18, y: armTop - 8, width: 36, height: 18)
            ctx.setFillColor(rgba(0.22, 0.24, 0.28, 1)); ctx.fillRoundedRect(in: br, radius: 4)
            ctx.setStrokeColor(rgba(0.92, 0.18, 0.16, 1)); ctx.setLineWidth(2.5); ctx.stroke(br)
        }
    }

    private static func drawWheel(ctx: CGContext, cx: CGFloat, cy: CGFloat, outerR: CGFloat, hubR: CGFloat) {
        let outerRect = CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2)
        ctx.saveGState()
        ctx.addEllipse(in: outerRect); ctx.clip()
        fillRadial(ctx, center: CGPoint(x: cx - outerR * 0.25, y: cy + outerR * 0.25), r0: 2, r1: outerR * 1.2,
                   colors: [rgba(0.24, 0.26, 0.30, 1), rgba(0.08, 0.09, 0.12, 1)], locs: [0, 1])
        ctx.restoreGState()
        ctx.setStrokeColor(rgba(0.04, 0.04, 0.06, 1)); ctx.setLineWidth(2.5)
        ctx.strokeEllipse(in: outerRect)
        // Iconic red wheel hub
        let hubRect = CGRect(x: cx - hubR, y: cy - hubR, width: hubR * 2, height: hubR * 2)
        ctx.saveGState()
        ctx.addEllipse(in: hubRect); ctx.clip()
        fillRadial(ctx, center: CGPoint(x: cx - hubR * 0.3, y: cy + hubR * 0.3), r0: 1, r1: hubR * 1.25,
                   colors: [rgba(1.0, 0.28, 0.20, 1), rgba(0.72, 0.06, 0.06, 1)], locs: [0, 1])
        ctx.restoreGState()
        ctx.setFillColor(rgba(0.18, 0.04, 0.04, 1))
        ctx.fillEllipse(in: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6))
    }

    // MARK: - Helper

    private static func alphaComposite(dst: inout [UInt8], src: [UInt8]) {
        for i in stride(from: 0, to: min(dst.count, src.count), by: 4) {
            let sa = Float(src[i + 3]) / 255.0
            if sa <= 0.001 { continue }
            let inv = 1.0 - sa
            dst[i] = UInt8(min(255, Float(src[i]) + Float(dst[i]) * inv))
            dst[i + 1] = UInt8(min(255, Float(src[i + 1]) + Float(dst[i + 1]) * inv))
            dst[i + 2] = UInt8(min(255, Float(src[i + 2]) + Float(dst[i + 2]) * inv))
            dst[i + 3] = 255
        }
    }
}

private extension CGContext {
    func fillRoundedRect(in rect: CGRect, radius: CGFloat) {
        let p = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        addPath(p)
        fillPath()
    }
}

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

    /// Cuts one pre-rendered sprite out of its sheet in the atlas's pixel format.
    static func cutSprite(_ sheet: CGImage, _ s: HiResSprite) -> [UInt8] {
        makeCanvas(w: s.w, h: s.h) { ctx, w, h in
            if let img = sheet.cropping(to: CGRect(x: s.x, y: s.y, width: s.w, height: s.h)) {
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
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

    // MARK: - Grass

    static let carpetSize = 1024

    /// Seamless square of short overlapping grass blades, laid over the whole island at 2 pixels per point.
    static let grassCarpet: [UInt8] =
        makeCanvas(w: carpetSize, h: carpetSize) { ctx, w, h in
            var rng: UInt32 = 0x6A55E
            ctx.setFillColor(rgba(0.17, 0.33, 0.12, 1))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let count = 24_000
            for i in 0..<count {
                // Back to front, so nearer blades overlap the roots of those behind
                let y = h * (1 - CGFloat(i) / CGFloat(count))
                let x = seedRand(&rng) * w
                let len = 13 + seedRand(&rng) * 15
                let lean = (seedRand(&rng) - 0.42) * 17
                let half = 1.3 + seedRand(&rng) * 1.1
                let tone = seedRand(&rng), warm = seedRand(&rng)
                ctx.setFillColor(rgba(0.19 + 0.14 * tone + 0.06 * warm, 0.39 + 0.19 * tone, 0.15 + 0.09 * tone - 0.03 * warm, 1))
                for ox in [-w, 0, w] where x + ox > -40 && x + ox < w + 40 {
                    for oy in [-h, 0, h] where y + oy > -40 && y + oy < h + 40 {
                        let px = x + ox, py = y + oy
                        ctx.move(to: CGPoint(x: px - half, y: py))
                        ctx.addQuadCurve(to: CGPoint(x: px + lean, y: py + len), control: CGPoint(x: px - half + lean * 0.15, y: py + len * 0.6))
                        ctx.addQuadCurve(to: CGPoint(x: px + half, y: py), control: CGPoint(x: px + half + lean * 0.35, y: py + len * 0.5))
                        ctx.fillPath()
                    }
                }
            }
        }

    // MARK: - Solid disc for rounded buttons

    static func renderDisc() -> [UInt8] {
        makeCanvas(w: 128, h: 128) { ctx, w, h in
            ctx.setFillColor(rgba(1, 1, 1))
            ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: w - 2, height: h - 2))
        }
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

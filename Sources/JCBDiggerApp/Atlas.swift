import AppKit
import CoreGraphics
import CoreText
import Foundation
import JCBDiggerCore
import Metal
import simd

struct AtlasRect {
    let uv: SIMD4<Float>
    let w: Int
    let h: Int
}

enum FontStyle: CaseIterable {
    case mono
    case display

    var pixelSize: Int {
        switch self {
        case .mono: return 34
        case .display: return 72
        }
    }

    var ctFont: CTFont {
        CTFontCreateWithName("Menlo-Bold" as CFString, CGFloat(pixelSize), nil)
    }
}

struct GlyphInfo {
    let rect: AtlasRect
    let cell: CGSize
    let advance: CGFloat
    let pad: CGFloat
    let descentPad: CGFloat
}

final class Atlas {
    let texture: MTLTexture
    let size: Int = 4096
    private var rects: [String: AtlasRect] = [:]
    var glyphs: [FontStyle: [Character: GlyphInfo]] = [:]

    init?(device: MTLDevice) {
        let size = 4096
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        var rects: [String: AtlasRect] = [:]
        var glyphs: [FontStyle: [Character: GlyphInfo]] = [:]
        var cursorX = 8
        var cursorY = 8
        var rowH = 0

        func packRGBA(name: String?, w: Int, h: Int, data: [UInt8]) -> AtlasRect {
            if cursorX + w + 8 >= size {
                cursorX = 8
                cursorY += rowH + 8
                rowH = 0
            }
            let x0 = cursorX
            let y0 = cursorY
            for r in 0..<h {
                let dst = ((y0 + r) * size + x0) * 4
                let src = r * w * 4
                pixels.replaceSubrange(dst..<(dst + w * 4), with: data[src..<(src + w * 4)])
            }
            cursorX += w + 8
            rowH = max(rowH, h)
            let f = Float(size)
            let rect = AtlasRect(
                uv: SIMD4(Float(x0) / f, Float(y0 + h) / f, Float(x0 + w) / f, Float(y0) / f),
                w: w, h: h
            )
            if let n = name { rects[n] = rect }
            return rect
        }

        // Solid white & VFX particles
        _ = packRGBA(name: "white", w: 8, h: 8, data: [UInt8](repeating: 255, count: 8 * 8 * 4))
        _ = packRGBA(name: "vfx_dot", w: 64, h: 64, data: HiResArtwork.renderGlowDot())
        _ = packRGBA(name: "vfx_puff", w: 64, h: 64, data: HiResArtwork.renderPuff())
        _ = packRGBA(name: "vfx_clod", w: 64, h: 64, data: HiResArtwork.renderClod())
        _ = packRGBA(name: "vfx_ring", w: 128, h: 128, data: HiResArtwork.renderRing())
        _ = packRGBA(name: "hr_shadow", w: 128, h: 64, data: HiResArtwork.renderShadow())

        // 2027 Hi-Res Diorama Terrain & Shoreline Textures (256x112 aspect-matched 4-variant overlays)
        let tw = HiResArtwork.terrainW
        let th = HiResArtwork.terrainH
        for v in 0..<4 {
            _ = packRGBA(name: "hr_grass_\(v)", w: tw, h: th, data: HiResArtwork.renderGrassTile(variant: v))
            _ = packRGBA(name: "hr_undergrowth_\(v)", w: tw, h: th, data: HiResArtwork.renderUndergrowthOverlay(variant: v))
            _ = packRGBA(name: "hr_gravel_\(v)", w: tw, h: th, data: HiResArtwork.renderGravelOverlay(variant: v))
            _ = packRGBA(name: "hr_marsh_\(v)", w: tw, h: th, data: HiResArtwork.renderMarshOverlay(variant: v))
            _ = packRGBA(name: "hr_scrub_\(v)", w: tw, h: th, data: HiResArtwork.renderScrubOverlay(variant: v))
        }
        _ = packRGBA(name: "hr_gravel_fill", w: tw, h: th, data: HiResArtwork.renderGravelFill())
        _ = packRGBA(name: "hr_marsh_fill", w: tw, h: th, data: HiResArtwork.renderMarshFill())

        // Rounded sandy-beach & ocean-foam coastline corners (0=NW, 1=NE, 2=SW, 3=SE) & straight rims
        for i in 0..<4 {
            _ = packRGBA(name: "hr_corner_\(i)", w: tw, h: th, data: HiResArtwork.renderShoreCorner(index: i))
            _ = packRGBA(name: "hr_edge_\(i)", w: tw, h: th, data: HiResArtwork.renderShoreMaskAlpha(index: i))
        }

        // 3-stage earthen pits (128x128)
        for d in 0..<3 {
            _ = packRGBA(name: "hr_hole_\(d)", w: 128, h: 128, data: HiResArtwork.renderHole(depth: d))
        }

        // Hero 3D JCB 3CX (224x192, all 4 directions x shovel up/down x hoe up/down = 16 seamless poses!)
        for dir in 0..<4 {
            for sDown in 0...1 {
                for hDown in 0...1 {
                    let key = "hr_jcb_\(dir)_\(sDown)_\(hDown)"
                    _ = packRGBA(name: key, w: 224, h: 192, data: HiResArtwork.renderJCBComposite(dir: dir, shovelDown: sDown == 1, hoeDown: hDown == 1))
                }
            }
        }

        // Glossy 3D Meanie body + 4 directional eyes/mouth overlays
        _ = packRGBA(name: "hr_meanie_body", w: 128, h: 128, data: HiResArtwork.renderMeanieBody())
        for f in 0..<4 {
            _ = packRGBA(name: "hr_meanie_eyes_\(f)", w: 128, h: 128, data: HiResArtwork.renderMeanieEyes(facing: f))
        }

        // Authentic BBC MODE 2 small previews (for lives icons & BBC mode overlays)
        let l2p = JCBDiggerAssets.paletteLogicalToPhysical
        let rgb = JCBDiggerAssets.physicalRGB
        func packBBCSprite(name: String, id: Int, scaleX: Int, scaleY: Int, transparentZero: Bool = true) {
            let sp = JCBDiggerAssets.sprites[id]
            let w = sp.width * scaleX
            let h = sp.height * scaleY
            var buf = [UInt8](repeating: 0, count: w * h * 4)
            for sy in 0..<sp.height {
                for sx in 0..<sp.width {
                    let lc = Int(sp.pixels[sy * sp.width + sx] & 15)
                    if transparentZero && lc == 0 { continue }
                    let phys = Int(l2p[lc] & 7)
                    let (r, g, b) = rgb[phys]
                    for dy in 0..<scaleY {
                        for dx in 0..<scaleX {
                            let o = (((sy * scaleY + dy) * w) + (sx * scaleX + dx)) * 4
                            buf[o] = r; buf[o + 1] = g; buf[o + 2] = b; buf[o + 3] = 255
                        }
                    }
                }
            }
            _ = packRGBA(name: name, w: w, h: h, data: buf)
        }
        packBBCSprite(name: "jcb_right", id: 3, scaleX: 6, scaleY: 3)
        packBBCSprite(name: "jcb_left", id: 1, scaleX: 6, scaleY: 3)
        packBBCSprite(name: "meanie_left", id: 20, scaleX: 8, scaleY: 4)
        packBBCSprite(name: "tile_grass", id: 24, scaleX: 4, scaleY: 2, transparentZero: false)
        packBBCSprite(name: "tile_undergrowth", id: 25, scaleX: 4, scaleY: 2, transparentZero: false)
        packBBCSprite(name: "tile_sea", id: 27, scaleX: 4, scaleY: 2, transparentZero: false)
        packBBCSprite(name: "tile_scrub", id: 29, scaleX: 4, scaleY: 2, transparentZero: false)
        packBBCSprite(name: "hole_deep", id: 36, scaleX: 6, scaleY: 3)

        // Composite BBC JCB for retro overlays
        do {
            let sx = 6, sy = 3
            let cw = 32 * sx
            let ch = 36 * sy
            var buf = [UInt8](repeating: 0, count: cw * ch * 4)
            func stamp(_ id: Int, ox: Int, oy: Int) {
                let sp = JCBDiggerAssets.sprites[id]
                for y in 0..<sp.height {
                    for x in 0..<sp.width {
                        let lc = Int(sp.pixels[y * sp.width + x] & 15)
                        if lc == 0 { continue }
                        let phys = Int(l2p[lc] & 7)
                        let (r, g, b) = rgb[phys]
                        for dy in 0..<sy {
                            let py = (oy + y) * sy + dy
                            if py < 0 || py >= ch { continue }
                            for dx in 0..<sx {
                                let px = (ox + x) * sx + dx
                                if px < 0 || px >= cw { continue }
                                let o = (py * cw + px) * 4
                                buf[o] = r; buf[o + 1] = g; buf[o + 2] = b; buf[o + 3] = 255
                            }
                        }
                    }
                }
            }
            stamp(7, ox: 0, oy: 5)
            stamp(3, ox: 6, oy: 6)
            stamp(19, ox: 18, oy: 12)
            _ = packRGBA(name: "jcb_full", w: cw, h: ch, data: buf)
        }

        // Crisp ASCII + symbol glyphs
        for style in FontStyle.allCases {
            var table: [Character: GlyphInfo] = [:]
            let font = style.ctFont
            let ascent = CTFontGetAscent(font)
            let descent = CTFontGetDescent(font)
            let pad: CGFloat = 4
            let chars: [Character] = (32...126).compactMap { UnicodeScalar($0).map(Character.init) }
                + Array("·✕○←→↑↓⌃⌘")
            for ch in chars {
                let str = NSAttributedString(string: String(ch), attributes: [
                    .font: font,
                    .foregroundColor: NSColor.white,
                ])
                let line = CTLineCreateWithAttributedString(str)
                let adv = CTLineGetTypographicBounds(line, nil, nil, nil)
                let cw = max(8, Int(ceil(adv + pad * 2)))
                let chPx = max(8, Int(ceil(ascent + descent + pad * 2)))
                var img = [UInt8](repeating: 0, count: cw * chPx * 4)
                let cs = CGColorSpaceCreateDeviceRGB()
                if let ctx = CGContext(
                    data: &img, width: cw, height: chPx,
                    bitsPerComponent: 8, bytesPerRow: cw * 4, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) {
                    ctx.setShouldAntialias(true)
                    ctx.textPosition = CGPoint(x: pad, y: descent + pad)
                    CTLineDraw(line, ctx)
                }
                let r = packRGBA(name: nil, w: cw, h: chPx, data: img)
                table[ch] = GlyphInfo(rect: r, cell: CGSize(width: cw, height: chPx), advance: CGFloat(adv), pad: pad, descentPad: descent + pad)
            }
            glyphs[style] = table
        }

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb,
            width: size, height: size, mipmapped: false
        )
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.replace(
            region: MTLRegionMake2D(0, 0, size, size),
            mipmapLevel: 0,
            withBytes: pixels,
            bytesPerRow: size * 4
        )
        self.texture = tex
        self.rects = rects
        self.glyphs = glyphs
    }

    func rect(_ name: String) -> AtlasRect {
        rects[name] ?? rects["white"]!
    }
}

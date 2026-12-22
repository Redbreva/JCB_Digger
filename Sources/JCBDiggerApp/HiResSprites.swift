import CoreGraphics
import Foundation
import ImageIO
import JCBDiggerCore

/// Pre-rendered 3D digger parts & royal blue Meanies (built by tools/hires_sprites/pack_game_art.py).
/// Sizes and offsets are in BBC scanline units, so every part shares one scale and joins exactly.
struct HiResSprite: Decodable {
    let x: Int, y: Int, w: Int, h: Int       // pixels on the sheet, top-left origin
    let ox: Float, oy: Float                 // centre offset from the digger body's centre (y up)
    let uw: Float, uh: Float                 // drawn size
}

enum HiResSprites {
    /// World points per BBC scanline unit (between the playfield's 3.2 horizontal and 2.73 vertical).
    static let worldScale: Float = 2.9

    static let table = loadTable("digger_sprites")
    /// Bushes, thistles, stones, lily pads and reeds (tools/hires_sprites/pack_obstacles.py);
    /// ox, oy are measured from the point where the piece meets the ground.
    static let obstacles = loadTable("obstacles")

    /// Dug pits (3 depths) and Meanies trapped in them (tools/hires_sprites/render_pits.py);
    /// ox, oy are measured from the middle of the pit.
    static let pits = loadTable("pits")

    private static func loadTable(_ name: String) -> [String: HiResSprite] {
        guard let url = resourceURL(name, "json"),
              let data = try? Data(contentsOf: url),
              let t = try? JSONDecoder().decode([String: HiResSprite].self, from: data) else {
            fatalError("Missing or unreadable resource HiRes/\(name).json")
        }
        return t
    }

    static func loadSheet(_ name: String, _ ext: String = "png") -> CGImage {
        let img = loadPNG(resourceURL(name, ext), "HiRes/\(name).\(ext)")
        // Use the stored sRGB values unchanged, like the procedural artwork
        return img.copy(colorSpace: CGColorSpaceCreateDeviceRGB()) ?? img
    }

    /// App icon artwork: only needed by `--icon` at build time, so it isn't copied into the .app.
    static func loadIconArt(_ name: String) -> CGImage {
        loadPNG(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Icon"), "Icon/\(name).png")
    }

    private static func loadPNG(_ url: URL?, _ label: String) -> CGImage {
        guard let url,
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            fatalError("Missing or unreadable resource \(label)")
        }
        return img
    }

    /// The .app keeps the files in Contents/Resources/HiRes; `swift run` uses the package bundle.
    private static func resourceURL(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "HiRes")
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "HiRes")
    }

    /// Body centre from the player's top-left position (bytes, scanlines), as the BBC sprites are placed.
    static func bodyCentre(_ facing: Direction) -> SIMD2<Float> {
        (facing == .left || facing == .right) ? SIMD2(5.5, -12.5) : SIMD2(3, -19.5)
    }

    /// Exhaust tip and cab roof, relative to the body centre.
    static func exhaustTip(_ facing: Direction) -> SIMD2<Float> {
        switch facing {
        case .down: return SIMD2(2.7, -4.5)
        case .left: return SIMD2(-9, 10.2)
        case .up: return SIMD2(-2.7, 12)
        case .right: return SIMD2(9, 10.2)
        }
    }

    static func cabRoof(_ facing: Direction) -> SIMD2<Float> {
        switch facing {
        case .down: return SIMD2(0, 12.6)
        case .left: return SIMD2(8.2, 12.3)
        case .up: return SIMD2(0, -3.5)
        case .right: return SIMD2(-8.2, 12.3)
        }
    }

    /// Part names in the BBC drawing order: backhoe, body, shovel.
    static func diggerParts(facing: Direction, shovelDown: Bool, hoeDown: Bool) -> [String] {
        let d = facing.rawValue
        return ["jcb_hoe_\(hoeDown ? "down" : "up")_\(d)", "jcb_body_\(d)", "jcb_shovel_\(shovelDown ? "down" : "up")_\(d)"]
    }
}

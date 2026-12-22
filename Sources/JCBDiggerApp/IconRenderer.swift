import BBCIconMask
import CoreGraphics
import Foundation

/// App icon for JCB Digger: the 3D island scene (tools/hires_sprites/island_scene.py, icon view) - digger,
/// a Meanie down a pit, grass, beach and breaking surf - inside the standard macOS squircle.
enum IconRenderer {
    static func render(to url: URL) {
        BBCIconMask.render(
            to: url,
            backgroundColor: CGColor(red: 0.16, green: 0.36, blue: 0.10, alpha: 1),
            rimColor: CGColor(red: 1.0, green: 0.86, blue: 0.14, alpha: 0.90),
            rimWidth: 9
        ) { ctx, rect in
            ctx.interpolationQuality = .high
            ctx.draw(HiResSprites.loadIconArt("icon_scene"), in: rect)
        }
    }
}

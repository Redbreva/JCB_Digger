import BBCIconMask
import CoreGraphics
import Foundation
import JCBDiggerCore

/// Full-bleed macOS squircle icon showcasing the iconic yellow BBC Micro JCB 3CX digger
/// and magenta meanie on a vibrant emerald island framed by deep sea blue.
enum IconRenderer {
    static func render(to url: URL) {
        let l2p = JCBDiggerAssets.paletteLogicalToPhysical
        let rgb = JCBDiggerAssets.physicalRGB

        BBCIconMask.render(
            to: url,
            backgroundColor: CGColor(red: 0.04, green: 0.16, blue: 0.48, alpha: 1),
            rimColor: CGColor(red: 1.0, green: 0.86, blue: 0.12, alpha: 0.85),
            rimWidth: 8
        ) { ctx, rect in
            // Full-bleed sea gradient
            let cs = CGColorSpaceCreateDeviceRGB()
            let gradColors = [
                CGColor(red: 0.03, green: 0.12, blue: 0.42, alpha: 1),
                CGColor(red: 0.05, green: 0.34, blue: 0.78, alpha: 1),
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: gradColors, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
            }

            // Lush emerald island platform filling lower/mid squircle
            let islandRect = CGRect(x: rect.minX - 20, y: rect.minY - 20, width: rect.width + 40, height: rect.height * 0.62)
            ctx.setFillColor(CGColor(red: 0.08, green: 0.62, blue: 0.22, alpha: 1))
            ctx.fillEllipse(in: islandRect.insetBy(dx: -80, dy: -60))
            ctx.setFillColor(CGColor(red: 0.12, green: 0.84, blue: 0.28, alpha: 1))
            ctx.fillEllipse(in: islandRect.insetBy(dx: -50, dy: -30))

            // Deep pit accent under meanie
            ctx.setFillColor(CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 0.85))
            ctx.fillEllipse(in: CGRect(x: rect.midX + 125, y: rect.minY + 135, width: 175, height: 68))

            // Helper to stamp a BBC sprite cleanly (flipped to CoreGraphics bottom-up coords)
            func drawSprite(_ id: Int, originX: CGFloat, originY: CGFloat, pxW: CGFloat, pxH: CGFloat) {
                let sp = JCBDiggerAssets.sprites[id]
                for sy in 0..<sp.height {
                    for sx in 0..<sp.width {
                        let lc = Int(sp.pixels[sy * sp.width + sx] & 15)
                        if lc == 0 { continue }
                        let phys = Int(l2p[lc] & 7)
                        let (r, g, b) = rgb[phys]
                        ctx.setFillColor(CGColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1))
                        let ry = CGFloat(sp.height - 1 - sy)
                        ctx.fill(CGRect(x: originX + CGFloat(sx) * pxW, y: originY + ry * pxH, width: pxW + 0.5, height: pxH + 0.5))
                    }
                }
            }

            // Large heroic yellow JCB 3CX cleanly framed inside squircle
            let sX: CGFloat = 15
            let sY: CGFloat = 8
            let baseX = rect.minX + 185
            let baseY = rect.minY + 250
            drawSprite(7, originX: baseX - 90, originY: baseY + 50, pxW: sX, pxH: sY)
            drawSprite(3, originX: baseX, originY: baseY, pxW: sX, pxH: sY)
            drawSprite(19, originX: baseX + 180, originY: baseY + 100, pxW: sX, pxH: sY)

            // Iconic magenta meanie on right edge clear of shovel
            drawSprite(20, originX: rect.midX + 140, originY: rect.minY + 165, pxW: 16, pxH: 8)
        }
    }
}

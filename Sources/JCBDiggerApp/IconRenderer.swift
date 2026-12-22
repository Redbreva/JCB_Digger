import BBCIconMask
import CoreGraphics
import Foundation

/// Full-bleed 2027 Storybook 3D Miniature Diorama App Icon for JCB Digger v1.0.
/// Renders sunlit coastal ocean, sandy curved emerald island, earthen pit, gleaming 3D JCB 3CX,
/// and glossy magenta Meanie directly from HiResArtwork inside the standard macOS squircle.
enum IconRenderer {
    static func render(to url: URL) {
        BBCIconMask.render(
            to: url,
            backgroundColor: CGColor(red: 0.03, green: 0.24, blue: 0.58, alpha: 1),
            rimColor: CGColor(red: 1.0, green: 0.86, blue: 0.14, alpha: 0.90),
            rimWidth: 9
        ) { ctx, rect in
            let cs = CGColorSpaceCreateDeviceRGB()
            // Rich sunlit coastal ocean gradient filling upper backdrop
            let seaColors = [
                CGColor(red: 0.02, green: 0.18, blue: 0.48, alpha: 1),
                CGColor(red: 0.05, green: 0.48, blue: 0.82, alpha: 1),
            ] as CFArray
            if let g = CGGradient(colorsSpace: cs, colors: seaColors, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])
            }

            // Soft white foam + golden sandy beach arc + vibrant meadow island platform
            ctx.setFillColor(CGColor(red: 0.88, green: 0.98, blue: 1.0, alpha: 0.72))
            ctx.fillEllipse(in: CGRect(x: rect.minX - 110, y: rect.minY - 120, width: rect.width + 220, height: rect.height * 0.78))
            ctx.setFillColor(CGColor(red: 0.94, green: 0.84, blue: 0.56, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: rect.minX - 100, y: rect.minY - 120, width: rect.width + 200, height: rect.height * 0.74))
            ctx.setFillColor(CGColor(red: 0.20, green: 0.68, blue: 0.20, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: rect.minX - 90, y: rect.minY - 120, width: rect.width + 180, height: rect.height * 0.69))

            func drawBitmap(_ data: [UInt8], w: Int, h: Int, dst: CGRect, tint: (CGFloat, CGFloat, CGFloat)? = nil) {
                var tinted = data
                if let (tr, tg, tb) = tint {
                    for i in stride(from: 0, to: tinted.count, by: 4) {
                        tinted[i] = UInt8(min(255, CGFloat(tinted[i]) * tr))
                        tinted[i + 1] = UInt8(min(255, CGFloat(tinted[i + 1]) * tg))
                        tinted[i + 2] = UInt8(min(255, CGFloat(tinted[i + 2]) * tb))
                    }
                }
                tinted.withUnsafeBytes { raw in
                    guard let dp = CGDataProvider(data: Data(raw) as CFData),
                          let img = CGImage(
                              width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: w * 4, space: cs,
                              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                              provider: dp, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                          ) else { return }
                    ctx.draw(img, in: dst)
                }
            }

            // Soft contact shadows
            let shadow = HiResArtwork.renderShadow()
            drawBitmap(shadow, w: 128, h: 64, dst: CGRect(x: rect.minX + 100, y: rect.minY + 195, width: 450, height: 110))

            // 3D deep earthen pit on right side
            let pit = HiResArtwork.renderHole(depth: 2)
            drawBitmap(pit, w: 128, h: 128, dst: CGRect(x: rect.midX + 95, y: rect.minY + 125, width: 250, height: 210))

            // Heroic 3D yellow JCB 3CX (facing right, shovel slightly raised, rear boom dramatic)
            let jcb = HiResArtwork.renderJCBComposite(dir: 3, shovelDown: false, hoeDown: true)
            drawBitmap(jcb, w: 224, h: 192, dst: CGRect(x: rect.minX + 45, y: rect.minY + 150, width: 575, height: 492))

            // Glossy 3D vibrant magenta Meanie peeking right out of the pit
            let mBody = HiResArtwork.renderMeanieBody()
            let mEyes = HiResArtwork.renderMeanieEyes(facing: 1)
            let mRect = CGRect(x: rect.midX + 118, y: rect.minY + 175, width: 204, height: 204)
            drawBitmap(mBody, w: 128, h: 128, dst: mRect, tint: (1.0, 0.24, 0.90))
            drawBitmap(mEyes, w: 128, h: 128, dst: mRect)
        }
    }
}

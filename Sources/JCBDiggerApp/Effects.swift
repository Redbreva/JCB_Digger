import Foundation
import simd

/// Lightweight particle, expanding ring, floating score popup, and screen-shake VFX engine
/// for JCB Digger v1.0 (2027 Hi-Res Diorama mode).
final class VFXEngine {
    struct Particle {
        var sprite: String
        var x: Float // World X in screen-scaled pic coords (or world bytes * scale? Stored in WORLD bytes/scanlines!)
        var y: Float // World Y (scanlines from bottom)
        var vx: Float
        var vy: Float
        var size: Float
        var grow: Float
        var life: Float
        var maxLife: Float
        var rotation: Float
        var rotSpeed: Float
        var col: RGBA
        var additive: Bool
    }

    struct FloatingPopup {
        var text: String
        var wx: Float // World X (bytes)
        var wy: Float // World Y (scanlines)
        var life: Float
        var maxLife: Float
        var col: RGBA
    }

    var particles: [Particle] = []
    var popups: [FloatingPopup] = []
    var shakeMag: Float = 0
    var flashColor: SIMD3<Float> = SIMD3(1, 0.92, 0.5)
    var flashAlpha: Float = 0

    func reset() {
        particles.removeAll(keepingCapacity: true)
        popups.removeAll(keepingCapacity: true)
        shakeMag = 0
        flashAlpha = 0
    }

    func update(dt: Float) {
        shakeMag = max(0, shakeMag - dt * 28.0)
        flashAlpha = max(0, flashAlpha - dt * 2.4)

        var i = 0
        while i < particles.count {
            particles[i].life -= dt
            if particles[i].life <= 0 {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
                continue
            }
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            particles[i].size += particles[i].grow * dt
            particles[i].rotation += particles[i].rotSpeed * dt
            particles[i].vy -= (particles[i].additive ? 0 : 75.0) * dt
            i += 1
        }

        var j = 0
        while j < popups.count {
            popups[j].life -= dt
            if popups[j].life <= 0 {
                popups.swapAt(j, popups.count - 1)
                popups.removeLast()
                continue
            }
            popups[j].wy += 36.0 * dt
            j += 1
        }
    }

    func spawnExhaustPuff(wx: Float, wy: Float) {
        guard particles.count < 260 else { return }
        particles.append(Particle(
            sprite: "vfx_puff",
            x: wx + Float.random(in: -0.6...0.6),
            y: wy,
            vx: Float.random(in: -1.8...1.8),
            vy: Float.random(in: 12...22),
            size: 16,
            grow: 22,
            life: 0.45,
            maxLife: 0.45,
            rotation: Float.random(in: 0...6.28),
            rotSpeed: Float.random(in: -1.5...1.5),
            col: color(0.95, 0.96, 0.98, 0.34),
            additive: false
        ))
    }

    func spawnTerrainClear(wx: Float, wy: Float, tile: UInt8, points: Int) {
        let tint: RGBA
        switch tile {
        case 1: tint = color(0.18, 0.72, 0.22, 1.0)  // Undergrowth leaves
        case 2: tint = color(0.76, 0.68, 0.56, 1.0)  // Gravel stones
        default: tint = color(0.45, 0.58, 0.22, 1.0) // Scrub twigs
        }
        for _ in 0..<12 {
            let ang = Float.random(in: 0...Float.pi * 2)
            let spd = Float.random(in: 8...22)
            particles.append(Particle(
                sprite: "vfx_clod",
                x: wx, y: wy,
                vx: cos(ang) * spd * 0.42,
                vy: sin(ang) * spd * 2.2 + 28,
                size: Float.random(in: 9...15),
                grow: -8,
                life: Float.random(in: 0.35...0.58),
                maxLife: 0.58,
                rotation: Float.random(in: 0...6.28),
                rotSpeed: Float.random(in: -6...6),
                col: tint,
                additive: false
            ))
        }
        popups.append(FloatingPopup(text: "+\(points)", wx: wx, wy: wy + 12, life: 0.85, maxLife: 0.85, col: color(1.0, 0.95, 0.30)))
    }

    func spawnDig(wx: Float, wy: Float, depth: Int) {
        shakeMag = max(shakeMag, 3.2 + Float(depth) * 1.4)
        for _ in 0..<14 {
            let ang = Float.random(in: 0...Float.pi * 2)
            let spd = Float.random(in: 8...26)
            particles.append(Particle(
                sprite: "vfx_clod",
                x: wx, y: wy,
                vx: cos(ang) * spd * 0.45,
                vy: abs(sin(ang)) * spd * 2.6 + 26,
                size: Float.random(in: 10...17),
                grow: -10,
                life: Float.random(in: 0.35...0.6),
                maxLife: 0.6,
                rotation: Float.random(in: 0...6.28),
                rotSpeed: Float.random(in: -8...8),
                col: color(0.48, 0.31, 0.16, 1.0),
                additive: false
            ))
        }
    }

    func spawnMeanieBury(wx: Float, wy: Float, points: Int) {
        shakeMag = max(shakeMag, 6.0)
        flashColor = SIMD3(1.0, 0.9, 0.4)
        flashAlpha = 0.18
        for _ in 0..<18 {
            let ang = Float.random(in: 0...Float.pi * 2)
            let spd = Float.random(in: 12...30)
            particles.append(Particle(
                sprite: "vfx_dot",
                x: wx, y: wy,
                vx: cos(ang) * spd * 0.45,
                vy: sin(ang) * spd * 2.0 + 18,
                size: Float.random(in: 18...28),
                grow: -16,
                life: Float.random(in: 0.45...0.75),
                maxLife: 0.75,
                rotation: 0, rotSpeed: 0,
                col: color(1.0, 0.85, 0.2, 1.0, intensity: 1.5),
                additive: true
            ))
        }
        particles.append(Particle(
            sprite: "vfx_ring", x: wx, y: wy, vx: 0, vy: 0,
            size: 28, grow: 140, life: 0.45, maxLife: 0.45,
            rotation: 0, rotSpeed: 0,
            col: color(1.0, 0.9, 0.35, 0.9, intensity: 1.4),
            additive: true
        ))
        popups.append(FloatingPopup(text: "+\(points)", wx: wx, wy: wy + 18, life: 1.1, maxLife: 1.1, col: color(1.0, 0.92, 0.18)))
    }

    func spawnWaterSplash(wx: Float, wy: Float, points: Int) {
        shakeMag = max(shakeMag, 5.0)
        particles.append(Particle(
            sprite: "vfx_ring", x: wx, y: wy, vx: 0, vy: 0,
            size: 24, grow: 160, life: 0.55, maxLife: 0.55,
            rotation: 0, rotSpeed: 0,
            col: color(0.75, 0.96, 1.0, 0.95, intensity: 1.3),
            additive: true
        ))
        for _ in 0..<18 {
            let ang = Float.random(in: 0...Float.pi * 2)
            let spd = Float.random(in: 10...28)
            particles.append(Particle(
                sprite: "vfx_puff", x: wx, y: wy,
                vx: cos(ang) * spd * 0.45,
                vy: abs(sin(ang)) * spd * 2.2 + 24,
                size: Float.random(in: 12...20),
                grow: 10,
                life: Float.random(in: 0.4...0.65),
                maxLife: 0.65,
                rotation: 0, rotSpeed: 0,
                col: color(0.86, 0.98, 1.0, 0.9),
                additive: false
            ))
        }
        popups.append(FloatingPopup(text: "SPLASH! +\(points)", wx: wx, wy: wy + 18, life: 1.2, maxLife: 1.2, col: color(0.45, 0.96, 1.0)))
    }

    func spawnPlayerHit(wx: Float, wy: Float) {
        shakeMag = 10.0
        flashColor = SIMD3(1.0, 0.2, 0.15)
        flashAlpha = 0.28
        for _ in 0..<22 {
            let ang = Float.random(in: 0...Float.pi * 2)
            let spd = Float.random(in: 10...30)
            particles.append(Particle(
                sprite: "vfx_dot", x: wx, y: wy,
                vx: cos(ang) * spd * 0.5, vy: sin(ang) * spd * 2.2,
                size: Float.random(in: 20...34),
                grow: -18, life: 0.65, maxLife: 0.65,
                rotation: 0, rotSpeed: 0,
                col: color(1.0, 0.35, 0.1, 1.0, intensity: 1.6),
                additive: true
            ))
        }
    }

    func spawnBannerPopup(text: String, wx: Float, wy: Float, col: RGBA) {
        popups.append(FloatingPopup(text: text, wx: wx, wy: wy + 22, life: 1.4, maxLife: 1.4, col: col))
    }
}

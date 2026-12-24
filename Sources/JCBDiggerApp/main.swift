import AppKit
import BBCAppShell
import BBCFrame
import CoreGraphics
import Foundation
import ImageIO
import JCBDiggerCore
import Metal
import MetalKit
import UniformTypeIdentifiers

enum SnapshotRunner {
    static func run(outputDir: URL) {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        guard let device = MTLCreateSystemDefaultDevice(),
              let renderer = Renderer(device: device) else {
            fputs("SnapshotRunner: Metal unavailable\n", stderr)
            exit(1)
        }

        let w = 2048, h = 1664
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: renderer.outputFormat, width: w, height: h, mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc) else { exit(1) }

        let viewSize = FrameLayout.logical
        let layout = FrameLayout.fit(viewSize)
        let input = InputManager()
        let audio = AudioEngine()
        audio.enabled = false
        audio.musicEnabled = false

        let shots: [(String, DisplayMode, (GameScene) -> Void)] = [
            ("00_title.png", .modern, { _ in }),
            ("01_gameplay_hires.png", .modern, { sc in
                sc.game.startNewGame()
                sc.game._setStateForTesting(
                    mode: .playing,
                    islandIndex: 0,
                    stage: 0,
                    round: 0,
                    score: 420,
                    spareLives: 2,
                    player: PlayerState(x: 0x30, y: 0x90, facing: .right, frontShovelLowered: false, rearBackhoeLowered: false),
                    meanies: [
                        MeanieActor(slot: 1, x: 0x28, y: 0xE4, facing: .right, animTimer: 3, status: .roaming),
                        MeanieActor(slot: 2, x: 0x3C, y: 0xC4, facing: .left, animTimer: 1, status: .roaming),
                        MeanieActor(slot: 3, x: 0x38, y: 0x54, facing: .right, animTimer: 4, status: .roaming),
                    ],
                    holes: [HoleState(x: 0x24, y: 0x98, depth: 2)],
                    camX: 0,
                    camY: 0
                )
                sc.vfx.spawnTerrainClear(wx: 66, wy: 128, tile: 1, points: 20)
                sc.vfx.update(dt: 0.14)
            }),
            ("02_digging_hires.png", .modern, { sc in
                sc.game.startNewGame()
                sc.game._setStateForTesting(
                    mode: .playing,
                    islandIndex: 1,
                    stage: 1,
                    round: 1,
                    score: 1280,
                    spareLives: 2,
                    player: PlayerState(x: 0x2C, y: 0x90, facing: .left, frontShovelLowered: true, rearBackhoeLowered: true),
                    meanies: [
                        MeanieActor(slot: 1, x: 0x1C, y: 0x7C, facing: .right, animTimer: 2, status: .trapped(holeIndex: 0)),
                        MeanieActor(slot: 2, x: 0x38, y: 0xC0, facing: .left, animTimer: 3, status: .roaming),
                    ],
                    holes: [
                        HoleState(x: 0x1B, y: 0x7A, depth: 2, trappedMeanieSlot: 1, escapeTimer: 90),
                        HoleState(x: 0x37, y: 0x82, depth: 1),
                    ],
                    camX: 0,
                    camY: 0,
                    mapCellOverrides: [
                        28 * JCBDiggerGame.mapWidth + 3: 2,
                        28 * JCBDiggerGame.mapWidth + 4: 2,
                        29 * JCBDiggerGame.mapWidth + 3: 2,
                        29 * JCBDiggerGame.mapWidth + 4: 2,
                        24 * JCBDiggerGame.mapWidth + 3: 4,
                    ]
                )
                sc.vfx.spawnDig(wx: 55, wy: 130, depth: 1)
                sc.vfx.update(dt: 0.12)
            }),
            ("03_bbc_micro.png", .micro, { sc in
                sc.game.startNewGame()
                sc.game._setStateForTesting(
                    mode: .playing,
                    islandIndex: 0,
                    stage: 0,
                    round: 0,
                    score: 420,
                    spareLives: 2,
                    player: PlayerState(x: 0x30, y: 0x90, facing: .right, frontShovelLowered: false, rearBackhoeLowered: false),
                    meanies: [
                        MeanieActor(slot: 1, x: 0x28, y: 0xE4, facing: .right, animTimer: 3, status: .roaming),
                        MeanieActor(slot: 2, x: 0x3C, y: 0xC4, facing: .left, animTimer: 1, status: .roaming),
                        MeanieActor(slot: 3, x: 0x38, y: 0x54, facing: .right, animTimer: 4, status: .roaming),
                    ],
                    holes: [HoleState(x: 0x24, y: 0x98, depth: 2)],
                    camX: 0,
                    camY: 0
                )
            }),
            ("08_title_bbc.png", .micro, { _ in }),
            ("09_briefing.png", .modern, { $0.pressKey(7) }),
            ("04_controls.png", .modern, { sc in
                sc.game.showControls()
            }),
            ("05_high_scores.png", .modern, { sc in
                sc.game.showHighScores()
            }),
            ("06_map_hires.png", .modern, { sc in
                sc.game.startNewGame()
                sc.toggleMap()
            }),
            ("07_map_bbc.png", .micro, { sc in
                sc.game.startNewGame()
                sc.toggleMap()
            }),
        ]

        let frame = FrameData()
        let tmpURL = outputDir.appendingPathComponent(".snap_hs.json")
        for (name, mode, setup) in shots {
            try? FileManager.default.removeItem(at: tmpURL)
            let store = JCBDiggerHighScoreStore(fileURL: tmpURL)
            if name == "05_high_scores.png" {
                store.insert(name: "Mark", score: 4250, level: 3)
                store.insert(name: "Acorn", score: 2100, level: 2)
            }
            let game = JCBDiggerGame(highScores: store)
            let sc = GameScene(renderer: renderer, audio: audio, input: input, game: game)
            sc.displayMode = mode
            sc.hostViewSize = viewSize
            sc.stripRect = layout.strip
            setup(sc)
            sc.update(dt: 0.016, into: frame)
            frame.picturePx = layout.picturePixels(viewSize: viewSize, targetWidth: w, targetHeight: h)

            let scaleX = Float(w) / Float(viewSize.width)
            let scaleY = Float(h) / Float(viewSize.height)
            let picRect = layout.picture
            let picScaleY = Float(picRect.height) / GameScene.picH
            let pfOriginX = Float(picRect.origin.x) * scaleX
            let pfTopFromTop = Float(viewSize.height - (picRect.origin.y + picRect.height)) * scaleY + GameScene.topHudH * picScaleY * scaleY
            let pfH = (GameScene.picH - GameScene.topHudH - GameScene.botHudH) * picScaleY * scaleY
            frame.playfieldPx = SIMD4(pfOriginX, pfTopFromTop, Float(picRect.width) * scaleX, pfH)

            guard let cb = renderer.queue.makeCommandBuffer() else { exit(1) }
            renderer.render(frame: frame, to: target, commandBuffer: cb, useSemaphore: false)
            cb.commit()
            cb.waitUntilCompleted()

            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            let cs = CGColorSpaceCreateDeviceRGB()
            if let dp = CGDataProvider(data: Data(bytes) as CFData),
               let img = CGImage(
                   width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                   bytesPerRow: w * 4, space: cs,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                   provider: dp, decode: nil, shouldInterpolate: false, intent: .defaultIntent
               ) {
                let destURL = outputDir.appendingPathComponent(name)
                if let dest = CGImageDestinationCreateWithURL(destURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, img, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
        }
        try? FileManager.default.removeItem(at: tmpURL)
        print("Snapshots written to \(outputDir.path)")
    }
}

final class GameView: MTKView, MTKViewDelegate {
    let renderer: Renderer
    let scene: GameScene
    let input: InputManager
    private let frameData = FrameData()
    private var lastTime: CFTimeInterval = CACurrentMediaTime()
    private var layout = FrameLayout.fit(FrameLayout.logical)

    init(frame: NSRect, device: MTLDevice, renderer: Renderer, scene: GameScene, input: InputManager) {
        self.renderer = renderer
        self.scene = scene
        self.input = input
        super.init(frame: frame, device: device)
        self.colorPixelFormat = renderer.outputFormat
        self.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        self.preferredFramesPerSecond = 60
        self.delegate = self

        let tracking = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(tracking)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { true }

    override func keyDown(with event: NSEvent) {
        input.keyDown(event.keyCode, characters: event.characters)
    }

    override func keyUp(with event: NSEvent) {
        input.keyUp(event.keyCode)
    }

    override func flagsChanged(with event: NSEvent) {
        input.flagsChanged(event.modifierFlags)
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        scene.stripHover = KeyStrip.hit(layout.strip, p)
    }

    override func mouseExited(with event: NSEvent) {
        scene.stripHover = nil
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let f = KeyStrip.fKeyNumber(at: p, in: layout.strip) {
            scene.pressKey(f)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0.0, now - lastTime))
        lastTime = now

        layout = FrameLayout.fit(bounds.size)
        scene.hostViewSize = bounds.size
        scene.stripRect = layout.strip
        scene.update(dt: dt, into: frameData)

        guard let drawable = currentDrawable,
              let cb = renderer.queue.makeCommandBuffer() else { return }
        let tw = drawable.texture.width
        let th = drawable.texture.height
        frameData.picturePx = layout.picturePixels(viewSize: bounds.size, targetWidth: tw, targetHeight: th)

        let scaleX = Float(tw) / max(1, Float(bounds.size.width))
        let scaleY = Float(th) / max(1, Float(bounds.size.height))
        let picRect = layout.picture
        let picScaleY = Float(picRect.height) / GameScene.picH
        let pfOriginX = Float(picRect.origin.x) * scaleX
        let pfTopFromTop = Float(bounds.size.height - (picRect.origin.y + picRect.height)) * scaleY + GameScene.topHudH * picScaleY * scaleY
        let pfH = (GameScene.picH - GameScene.topHudH - GameScene.botHudH) * picScaleY * scaleY
        frameData.playfieldPx = SIMD4(pfOriginX, pfTopFromTop, Float(picRect.width) * scaleX, pfH)

        renderer.render(frame: frameData, to: drawable.texture, commandBuffer: cb)
        cb.present(drawable)
        cb.commit()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, GameSceneHost {
    var window: NSWindow!
    var scene: GameScene?
    var input: InputManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let renderer = Renderer(device: device) else {
            let alert = NSAlert()
            alert.messageText = "Metal is required to run JCB Digger."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        let input = InputManager()
        let audio = AudioEngine()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        for _ in 0..<Int.random(in: 0..<8000) { scene.game.nextRandom() } // a different start each launch
        scene.host = self
        self.input = input
        self.scene = scene

        window = BBCAppShell.makeWindow(BBCWindowConfig(title: "JCB Digger"))
        window.acceptsMouseMovedEvents = true
        let rect = window.contentRect(forFrameRect: window.frame)

        let view = GameView(frame: rect, device: device, renderer: renderer, scene: scene, input: input)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
        buildMenu()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillResignActive(_ notification: Notification) {
        input?.clearAll()
        scene?.pauseIfPlaying()
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    private func buildMenu() {
        BBCAppShell.installStandardMenu(BBCMenuConfig(
            appName: "JCB Digger",
            onPauseResume: { [weak self] in self?.scene?.pressKey(2) },
            onEndGame: { [weak self] in self?.scene?.pressKey(11) },
            onToggleDisplayMode: { [weak self] in self?.scene?.pressKey(12) },
            onToggleFullScreen: { [weak self] in self?.toggleFullScreen() }
        ))
    }
}

if BBCAppShell.handleStandardCLI(
    onIcon: { IconRenderer.render(to: $0) },
    onSnapshot: { SnapshotRunner.run(outputDir: $0) }
) {
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()

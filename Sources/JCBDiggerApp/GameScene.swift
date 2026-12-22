import AppKit
import BBCController
import BBCFrame
import Foundation
import JCBDiggerCore
import simd

protocol GameSceneHost: AnyObject {
    func toggleFullScreen()
}

private struct PictureBatch {
    var batch: SpriteBatch
    let px0: Float
    let py0: Float
    let sx: Float
    let sy: Float

    mutating func rect(x: Float, y: Float, w: Float, h: Float, color: RGBA) {
        batch.rect(x: px0 + x * sx, y: py0 + y * sy, w: w * sx, h: h * sy, color: color)
    }

    mutating func border(x: Float, y: Float, w: Float, h: Float, t: Float, color: RGBA) {
        rect(x: x, y: y, w: w, h: t, color: color)
        rect(x: x, y: y + h - t, w: w, h: t, color: color)
        rect(x: x, y: y, w: t, h: h, color: color)
        rect(x: x + w - t, y: y, w: t, h: h, color: color)
    }

    mutating func text(_ s: String, x: Float, y: Float, size: Float, style: FontStyle = .mono, align: TextAlign = .left, color: RGBA) {
        batch.text(s, x: px0 + x * sx, y: py0 + y * sy, size: size * sy, style: style, align: align, color: color)
    }

    mutating func sprite(_ name: String, x: Float, y: Float, w: Float, h: Float, rotation: Float = 0, color: RGBA = RGBA(1, 1, 1, 1)) {
        batch.sprite(name, x: px0 + x * sx, y: py0 + y * sy, w: w * sx, h: h * sy, rotation: rotation, color: color)
    }
}

final class GameScene {
    static let picW: Float = 1024
    static let picH: Float = 768
    static let topHudH: Float = 44
    static let botHudH: Float = 24
    static let pfH: Float = picH - topHudH - botHudH // 700

    // Palette
    static let bbcRed = color(1.0, 0.14, 0.14)
    static let bbcGreen = color(0.16, 0.94, 0.34)
    static let bbcYellow = color(1.0, 0.92, 0.14)
    static let bbcBlue = color(0.18, 0.48, 1.0)
    static let bbcMagenta = color(1.0, 0.22, 0.92)
    static let bbcCyan = color(0.14, 0.94, 1.0)
    static let bbcWhite = color(0.96, 0.98, 1.0)
    static let bbcMuted = color(0.68, 0.76, 0.86)
    static let panelBg = color(0.015, 0.04, 0.08, 0.90)
    static let panelEdge = color(1.0, 0.88, 0.16, 0.95)

    // Stage-tinted glossy 3D Meanie colours matching &0E43: Cyan, Ruby Red, Cobalt Blue, Magenta, Charcoal
    static let stageMeanieColors: [RGBA] = [
        color(0.10, 0.95, 1.00), // Stage 1: Electric Cyan
        color(0.98, 0.20, 0.24), // Stage 2: Ruby Red
        color(0.26, 0.50, 1.00), // Stage 3: Cobalt Blue
        color(0.98, 0.24, 0.92), // Stage 4: Vibrant Magenta
        color(0.28, 0.32, 0.40), // Stage 5: Glossy Charcoal
    ]

    weak var host: GameSceneHost?
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let game: JCBDiggerGame
    let fb = Mode2Framebuffer()
    let vfx = VFXEngine()
    var controllerSession: BBCControllerSession { input.controllerSession }

    var displayMode: DisplayMode = .modern {
        didSet {
            audio.hiResMode = (displayMode == .modern)
            UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
        }
    }

    var hostViewSize: CGSize = FrameLayout.logical
    var stripRect: CGRect = FrameLayout.fit(FrameLayout.logical).strip
    var stripHover: Int?
    var animTime: Float = 0
    var entryName: String = ""
    var showBriefing = false

    private var prevPausePressed = false
    private var prevConfirmPressed = false
    private var prevBackPressed = false
    private var exhaustTimer: Float = 0

    init(renderer: Renderer, audio: AudioEngine, input: InputManager, game: JCBDiggerGame = JCBDiggerGame()) {
        self.renderer = renderer
        self.audio = audio
        self.input = input
        self.game = game

        if let saved = UserDefaults.standard.object(forKey: "displayMode") as? Int,
           let mode = DisplayMode(rawValue: saved) {
            self.displayMode = mode
        } else {
            self.displayMode = .modern
        }
        audio.hiResMode = (self.displayMode == .modern)

        input.onFKey = { [weak self] f in self?.pressKey(f) }
        input.onStartOrConfirm = { [weak self] in self?.handleConfirm() }
        input.onEscape = { [weak self] in self?.handleEscape() }
        input.onTextCharacter = { [weak self] ch in
            guard let self, self.game.mode == .highScoreEntry, self.entryName.count < 19 else { return }
            self.entryName.append(ch)
        }
        input.onBackspace = { [weak self] in
            guard let self, self.game.mode == .highScoreEntry, !self.entryName.isEmpty else { return }
            self.entryName.removeLast()
        }
        input.isGameplayActive = { [weak self] in
            guard let self else { return false }
            return self.game.mode == .playing || self.game.mode == .dying || self.game.mode == .islandClear || self.game.mode == .stageClear
        }
    }

    func pauseIfPlaying() {
        if game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear {
            game.togglePause()
        }
    }

    func handleConfirm() {
        switch game.mode {
        case .title:
            showBriefing = false
            vfx.reset()
            game.startNewGame()
        case .highScores, .controls:
            showBriefing = false
            game.returnToTitle()
        case .gameOver:
            vfx.reset()
            game.startNewGame()
        case .highScoreEntry:
            let finalName = entryName.trimmingCharacters(in: .whitespaces)
            game.submitHighScore(name: finalName)
            entryName = ""
            input.textEntryActive = false
        case .paused:
            controllerSession.clearPauseBanner()
            game.togglePause()
        default:
            break
        }
    }

    func handleEscape() {
        switch game.mode {
        case .playing, .dying, .islandClear, .stageClear:
            game.togglePause()
        case .paused:
            controllerSession.clearPauseBanner()
            game.togglePause()
        case .highScores, .controls:
            showBriefing = false
            game.returnToTitle()
        case .highScoreEntry:
            game.submitHighScore(name: entryName)
            entryName = ""
            input.textEntryActive = false
        default:
            if showBriefing { showBriefing = false }
        }
    }

    func pressKey(_ f: Int) {
        switch f {
        case 1: // PLAY / RESUME
            showBriefing = false
            if game.mode == .paused {
                controllerSession.clearPauseBanner()
                game.togglePause()
            } else if game.mode == .title || game.mode == .gameOver || game.mode == .highScores || game.mode == .controls {
                vfx.reset()
                game.startNewGame()
            }
        case 2: // PAUSE
            if game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear || game.mode == .paused {
                game.togglePause()
                if game.mode != .paused { controllerSession.clearPauseBanner() }
            }
        case 3: // SOUND
            audio.enabled.toggle()
        case 4: // MUSIC (Hi-Res only)
            if displayMode == .modern {
                audio.musicEnabled.toggle()
            }
        case 5: // HI-SCORES
            if game.mode == .highScores {
                game.returnToTitle()
            } else if game.mode == .title || game.mode == .gameOver || game.mode == .controls {
                showBriefing = false
                game.showHighScores()
            }
        case 6: // CONTROLS
            if game.mode == .controls {
                game.returnToTitle()
            } else if game.mode == .title || game.mode == .gameOver || game.mode == .highScores {
                showBriefing = false
                game.showControls()
            }
        case 7: // BRIEFING
            if game.mode == .title || game.mode == .highScores || game.mode == .controls {
                showBriefing.toggle()
                if showBriefing { game.returnToTitle() }
            }
        case 8: // CONTROL (KEYS / JOYSTICK)
            if game.mode == .title || game.mode == .paused {
                _ = controllerSession.cycleMode()
            }
        case 10: // FULLSCRN
            host?.toggleFullScreen()
        case 11: // END GAME / TITLE
            if game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear || game.mode == .paused || game.mode == .gameOver {
                showBriefing = false
                controllerSession.clearPauseBanner()
                vfx.reset()
                game.returnToTitle()
            }
        case 12: // Live HI-RES / BBC toggle
            displayMode = (displayMode == .modern) ? .micro : .modern
        default:
            break
        }
    }

    func stripKeys() -> [StripKey] {
        let isHiRes = (displayMode == .modern)
        let isTitle = game.mode == .title
        let isPlaying = game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear
        let isPaused = game.mode == .paused
        let f1Label = isPaused ? "RESUME" : "PLAY"
        let f1State: StripKey.State = isPlaying ? .on : ((isTitle || isPaused || game.mode == .gameOver) ? .normal : .dim)
        let f2State: StripKey.State = isPaused ? .on : (isPlaying ? .normal : .dim)
        let f3State: StripKey.State = audio.enabled ? .on : .normal
        let f4State: StripKey.State = isHiRes ? (audio.musicEnabled ? .on : .normal) : .dim
        let f5State: StripKey.State = game.mode == .highScores ? .on : ((isTitle || game.mode == .gameOver || game.mode == .controls) ? .normal : .dim)
        let f6State: StripKey.State = game.mode == .controls ? .on : ((isTitle || game.mode == .gameOver || game.mode == .highScores) ? .normal : .dim)
        let f7State: StripKey.State = showBriefing ? .on : (isTitle ? .normal : .dim)
        let f8Available = (isTitle || isPaused) && controllerSession.canToggleF8
        let f8State: StripKey.State = f8Available ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim
        let f11State: StripKey.State = (isPlaying || isPaused || game.mode == .gameOver) ? .normal : .dim

        return [
            StripKey(label: "F1", title: f1Label, state: f1State),
            StripKey(label: "F2", title: "PAUSE", status: isPaused ? "ON" : "", state: f2State),
            StripKey(label: "F3", title: "SOUND", status: audio.enabled ? "ON" : "OFF", state: f3State),
            StripKey(label: "F4", title: "MUSIC", status: isHiRes ? (audio.musicEnabled ? "ON" : "OFF") : "BBC", state: f4State),
            StripKey(label: "F5", title: "HI-SCORES", state: f5State),
            StripKey(label: "F6", title: "CONTROLS", state: f6State),
            StripKey(label: "F7", title: "BRIEFING", state: f7State),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title, state: f8State),
            StripKey.unused(9),
            StripKey(label: "F10", title: "FULLSCRN", state: .normal),
            StripKey.endGame(isActiveGame: isPlaying || isPaused, state: f11State),
            StripKey(label: "F12", title: "HI-RES", status: isHiRes ? "ON" : "BBC", state: isHiRes ? .on : .normal),
        ]
    }

    private func pollControllerButtons(dt: Double) {
        let isPlaying = game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear
        let tickRes = controllerSession.tick(
            dt: dt,
            isPlaying: isPlaying,
            isPaused: game.mode == .paused,
            allowBatteryPopup: isPlaying || game.mode == .paused
        )
        if tickRes.shouldAutoPause && isPlaying {
            pauseIfPlaying()
        }
        guard let pad = input.controllerMonitor.extendedGamepad else {
            prevPausePressed = false
            prevConfirmPressed = false
            prevBackPressed = false
            return
        }
        let pauseNow = pad.buttonMenu.isPressed || (pad.buttonOptions?.isPressed ?? false)
        if pauseNow && !prevPausePressed {
            if isPlaying || game.mode == .paused {
                game.togglePause()
                if game.mode != .paused { controllerSession.clearPauseBanner() }
            }
        }
        prevPausePressed = pauseNow

        let confirmNow = pad.buttonA.isPressed
        if confirmNow && !prevConfirmPressed {
            if game.mode == .title || game.mode == .paused || game.mode == .gameOver || game.mode == .highScores || game.mode == .controls {
                handleConfirm()
            }
        }
        prevConfirmPressed = confirmNow

        let backNow = pad.buttonB.isPressed
        if backNow && !prevBackPressed {
            if game.mode == .highScores || game.mode == .controls {
                handleEscape()
            }
        }
        prevBackPressed = backNow
    }

    func update(dt: Double, into frame: FrameData) {
        animTime += Float(dt)
        pollControllerButtons(dt: dt)

        let wasEntry = (game.mode == .highScoreEntry)
        let inp = input.currentInput()
        let prevPX = game.player.x, prevPY = game.player.y
        game.update(dt: dt, input: inp)

        if game.mode == .highScoreEntry && !wasEntry {
            entryName = ""
            input.textEntryActive = true
        } else if game.mode != .highScoreEntry && wasEntry {
            input.textEntryActive = false
        }

        // Dispatch audio, haptics, and VFX events
        for snd in game.consumeSounds() {
            audio.play(snd)
        }
        for hap in game.consumeHaptics() {
            input.playHaptic(hap)
        }
        for ev in game.consumeVisualEvents() {
            switch ev {
            case let .terrainCleared(wx, wy, tile, pts):
                vfx.spawnTerrainClear(wx: Float(wx), wy: Float(wy), tile: tile, points: pts)
            case let .dugHole(wx, wy, depth):
                vfx.spawnDig(wx: Float(wx), wy: Float(wy), depth: depth)
            case .filledHole:
                break
            case let .meanieBuried(wx, wy, pts):
                vfx.spawnMeanieBury(wx: Float(wx), wy: Float(wy), points: pts)
            case let .meanieDrowned(wx, wy, pts):
                vfx.spawnWaterSplash(wx: Float(wx), wy: Float(wy), points: pts)
            case let .playerDied(wx, wy):
                vfx.spawnPlayerHit(wx: Float(wx), wy: Float(wy))
            case .stageCleared:
                vfx.spawnBannerPopup(text: "WAVE CLEARED!", wx: Float(game.player.x), wy: Float(game.player.y), col: Self.bbcCyan)
            case .islandCleared:
                vfx.spawnBannerPopup(text: "+1000 ISLAND BONUS!", wx: Float(game.player.x), wy: Float(game.player.y), col: Self.bbcYellow)
            case let .extraLife(wx, wy):
                vfx.spawnBannerPopup(text: "1-UP!", wx: Float(wx), wy: Float(wy), col: Self.bbcGreen)
            }
        }

        // Gentle diesel exhaust puffs while driving in Hi-Res mode
        if displayMode == .modern && game.mode == .playing && (game.player.x != prevPX || game.player.y != prevPY) {
            exhaustTimer -= Float(dt)
            if exhaustTimer <= 0 {
                exhaustTimer = 0.14
                vfx.spawnExhaustPuff(wx: Float(game.player.x + 6), wy: Float(game.player.y + 8))
            }
        }
        vfx.update(dt: Float(dt))

        let isTitleMusic = (game.mode == .title && !showBriefing)
        let isPlayMusic = (game.mode == .playing || game.mode == .islandClear || game.mode == .stageClear)
        audio.setMusicContext(active: isTitleMusic || (displayMode == .modern && isPlayMusic), isTitle: isTitleMusic)
        input.updateLightBar(mode: game.mode)

        buildFrame(frame)
    }

    private func buildFrame(_ frame: FrameData) {
        frame.reset()
        let fullW = max(1, Float(hostViewSize.width))
        let fullH = max(1, Float(hostViewSize.height))
        frame.overlayXform = SIMD4(0, 0, 1.0 / fullW, 1.0 / fullH)

        let layout = FrameLayout.fit(hostViewSize)
        let picRect = layout.picture
        let sx = Float(picRect.width) / Self.picW
        let sy = Float(picRect.height) / Self.picH
        let px0 = Float(picRect.origin.x)
        let py0 = Float(picRect.origin.y)

        var p = PictureBatch(batch: SpriteBatch(atlas: renderer.atlas), px0: px0, py0: py0, sx: sx, sy: sy)

        let isHiRes = (displayMode == .modern)
        let inGameCanvas = (game.mode == .playing || game.mode == .paused || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear || game.mode == .gameOver)

        if isHiRes {
            buildHiResWorld(into: frame, inGameCanvas: inGameCanvas)
        } else {
            frame.ocean = nil
            if inGameCanvas {
                fb.render(game: game)
                frame.playfieldRGBA = fb.pixels
                frame.showPlayfield = true
            } else {
                frame.showPlayfield = false
                p.rect(x: 0, y: 0, w: Self.picW, h: Self.picH, color: color(0.0, 0.0, 0.04))
            }
        }

        // Top 44 pt HUD & Bottom 24 pt HUD bars
        p.rect(x: 0, y: Self.picH - Self.topHudH, w: Self.picW, h: Self.topHudH, color: color(0.01, 0.03, 0.07, isHiRes ? 0.96 : 1.0))
        p.rect(x: 0, y: Self.picH - Self.topHudH, w: Self.picW, h: 2, color: isHiRes ? color(0.95, 0.78, 0.16) : Self.bbcBlue)
        p.rect(x: 0, y: 0, w: Self.picW, h: Self.botHudH, color: color(0.01, 0.03, 0.07, isHiRes ? 0.96 : 1.0))
        p.rect(x: 0, y: Self.botHudH - 2, w: Self.picW, h: 2, color: isHiRes ? color(0.95, 0.78, 0.16) : Self.bbcBlue)

        // Top HUD text
        let scoreStr = String(format: "SCORE %06d", game.score)
        let highStr = String(format: "HIGH %06d", max(game.highScores.highest, game.score))
        let stageStr = "STAGE \(game.stageDisplayNumber)  ISLAND \(game.islandIndex + 1)"
        p.text(scoreStr, x: 24, y: Self.picH - 31, size: 22, align: .left, color: Self.bbcYellow)
        p.text(highStr, x: Self.picW * 0.5, y: Self.picH - 31, size: 22, align: .center, color: Self.bbcCyan)
        p.text(stageStr, x: Self.picW - 24, y: Self.picH - 31, size: 20, align: .right, color: Self.bbcGreen)

        // Bottom HUD
        if inGameCanvas {
            let shownLives = min(5, max(0, game.spareLives))
            p.text("LIVES", x: 16, y: 5, size: 12, align: .left, color: Self.bbcWhite)
            for i in 0..<shownLives {
                if isHiRes {
                    p.sprite("hr_jcb_3_0_0", x: 76 + Float(i) * 30, y: 12, w: 28, h: 24)
                } else {
                    p.sprite("jcb_right", x: 74 + Float(i) * 28, y: 11, w: 24, h: 14)
                }
            }
            p.text("CLEAR \(game.clearableRemaining) · MEANIES \(game.meaniesRemaining)",
                   x: 410, y: 5, size: 12, align: .center, color: Self.bbcYellow)

            let hintText: String
            let hintColor: RGBA
            if game.player.carriedMeanieSlot != nil {
                hintText = "MEANIE SCOOPED! DRIVE TO SEA!"
                hintColor = Self.bbcYellow
            } else if game.hasTrappedMeanie {
                hintText = "MEANIE TRAPPED! HOLD SHIFT TO BURY!"
                hintColor = Self.bbcCyan
            } else if game.player.rearBackhoeLowered {
                let d = game.activeDigDepth ?? 1
                hintText = "DIGGING PIT (DEPTH \(d)/3)"
                hintColor = Self.bbcYellow
            } else if game.player.frontShovelLowered {
                hintText = "SHOVEL DOWN · CLEAR / FILL / SCOOP"
                hintColor = Self.bbcCyan
            } else {
                hintText = "HOLD SHIFT: SHOVEL · TAP SPACE x3: PIT"
                hintColor = Self.bbcWhite
            }
            p.text(hintText, x: Self.picW - 16, y: 5, size: 11, align: .right, color: hintColor)
        } else {
            p.text("ACORNSOFT · 1984", x: 20, y: 5, size: 12, align: .left, color: Self.bbcMuted)
            p.text(isHiRes ? "2027 HI-RES DIORAMA EDITION · F12 FOR BBC MICRO" : "AUTHENTIC 1984 BBC MICRO MODE 2 · F12 FOR HI-RES",
                   x: Self.picW * 0.5, y: 5, size: 11, align: .center, color: Self.bbcCyan)
            p.text("v1.0", x: Self.picW - 20, y: 5, size: 12, align: .right, color: Self.bbcYellow)
        }

        // Overlays & Floating Score Popups
        if isHiRes && inGameCanvas {
            let alpha = game.tickAlpha
            let camX = Float(game.prevCamX) + Float(game.camX - game.prevCamX) * alpha
            let camY = Float(game.prevCamY) + Float(game.camY - game.prevCamY) * alpha
            for pop in vfx.popups {
                let sxP = ((pop.wx - camX) / 80.0) * Self.picW
                let syP = Self.botHudH + ((pop.wy - camY) / 256.0) * Self.pfH
                let fade = max(0, min(1, pop.life / pop.maxLife))
                p.text(pop.text, x: sxP, y: syP, size: 18, align: .center, color: RGBA(pop.col.x, pop.col.y, pop.col.z, fade))
            }
        }

        switch game.mode {
        case .title:
            if showBriefing {
                drawBriefingPanel(&p)
            } else {
                drawTitleScreen(&p, isHiRes: isHiRes)
            }
        case .highScores:
            drawHighScoresPanel(&p)
        case .controls:
            drawControlsPanel(&p)
        case .highScoreEntry:
            drawHighScoreEntryPanel(&p)
        case .paused:
            drawPausedOverlay(&p)
        case .islandClear:
            p.rect(x: 242, y: 330, w: 540, h: 112, color: Self.panelBg)
            p.border(x: 242, y: 330, w: 540, h: 112, t: 3, color: Self.bbcYellow)
            p.text("ISLAND CLEARED!", x: Self.picW * 0.5, y: 394, size: 32, style: .display, align: .center, color: Self.bbcYellow)
            p.text("+1000 BONUS POINTS", x: Self.picW * 0.5, y: 350, size: 18, align: .center, color: Self.bbcGreen)
        case .stageClear:
            p.rect(x: 242, y: 330, w: 540, h: 112, color: Self.panelBg)
            p.border(x: 242, y: 330, w: 540, h: 112, t: 3, color: Self.bbcCyan)
            p.text("WAVE CLEARED!", x: Self.picW * 0.5, y: 394, size: 32, style: .display, align: .center, color: Self.bbcCyan)
            p.text("NEXT STAGE READY", x: Self.picW * 0.5, y: 350, size: 18, align: .center, color: Self.bbcYellow)
        case .gameOver:
            p.rect(x: 282, y: 304, w: 460, h: 160, color: Self.panelBg)
            p.border(x: 282, y: 304, w: 460, h: 160, t: 3, color: Self.bbcRed)
            p.text("GAME OVER", x: Self.picW * 0.5, y: 404, size: 38, style: .display, align: .center, color: Self.bbcRed)
            p.text(String(format: "FINAL SCORE  %06d", game.score), x: Self.picW * 0.5, y: 364, size: 20, align: .center, color: Self.bbcYellow)
            p.text("PRESS SPACE OR F1 TO PLAY AGAIN", x: Self.picW * 0.5, y: 326, size: 14, align: .center, color: Self.bbcWhite)
        default:
            break
        }

        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: Double(animTime),
                into: &p.batch
            )
        }

        KeyStrip.draw(stripKeys(), into: &p.batch, strip: stripRect, hover: stripHover)
        frame.overlay = p.batch.items
    }

    // MARK: - 2027 Hi-Res HDR Miniature Diorama World

    private func buildHiResWorld(into frame: FrameData, inGameCanvas: Bool) {
        let alpha = game.tickAlpha
        let camX = inGameCanvas ? (Float(game.prevCamX) + Float(game.camX - game.prevCamX) * alpha) : 0
        let camY = inGameCanvas ? (Float(game.prevCamY) + Float(game.camY - game.prevCamY) * alpha) : 0

        let scaleX: Float = Self.picW / 80.0   // 12.8 pt per world X byte
        let scaleY: Float = Self.pfH / 256.0   // 2.734 pt per world Y scanline
        let tileW: Float = 16.0 * scaleX       // 204.8 pt
        let tileH: Float = 32.0 * scaleY       // 87.5 pt

        frame.worldXform = SIMD4(0, 0, 1.0 / Self.picW, 1.0 / Self.pfH)
        frame.ocean = OceanUniforms(
            params: SIMD4(animTime, camX * scaleX, camY * scaleY, Float(game.stage)),
            res: SIMD4(Self.picW, Self.pfH, 0, 0)
        )
        let shakeX = vfx.shakeMag > 0.1 ? (Float.random(in: -1...1) * vfx.shakeMag / Self.picW) : 0
        let shakeY = vfx.shakeMag > 0.1 ? (Float.random(in: -1...1) * vfx.shakeMag / Self.pfH) : 0
        frame.composite = CompositeUniforms(
            flash: SIMD4(vfx.flashColor.x, vfx.flashColor.y, vfx.flashColor.z, vfx.flashAlpha),
            shake: SIMD4(shakeX, shakeY, 1.18, 0.22)
        )

        var wb = SpriteBatch(atlas: renderer.atlas)
        var ab = SpriteBatch(atlas: renderer.atlas)

        guard inGameCanvas else {
            // Animated diorama backdrop behind Hi-Res Title / Controls / Hi-Scores
            frame.world = wb.items
            frame.worldAdditive = ab.items
            return
        }

        func cellAt(_ col: Int, _ row: Int) -> UInt8 {
            if col < 0 || col >= JCBDiggerGame.mapWidth || row < 0 || row >= JCBDiggerGame.mapHeight { return 3 }
            return game.mapCells[row * JCBDiggerGame.mapWidth + col]
        }

        func variantAt(_ col: Int, _ row: Int) -> Int {
            ((col &* 73) ^ (row &* 137)) & 3
        }

        let firstCol = max(0, Int(floor(camX / 16.0)) - 1)
        let lastCol = min(JCBDiggerGame.mapWidth - 1, Int(ceil((camX + 80.0) / 16.0)) + 1)
        let firstRow = max(0, Int(floor((1024.0 - (camY + 256.0)) / 32.0)) - 1)
        let lastRow = min(JCBDiggerGame.mapHeight - 1, Int(ceil((1024.0 - camY) / 32.0)) + 1)

        // Pass 1: Uniform meadow grass base & rounded sandy beach coastlines over animated ocean
        for row in firstRow...lastRow {
            let cellBotWorldY = Float(JCBDiggerGame.worldHeight - (row + 1) * 32)
            let cy = (cellBotWorldY - camY) * scaleY + tileH * 0.5
            for col in firstCol...lastCol {
                let tile = cellAt(col, row)
                if tile == 3 { continue } // Let animated sunlit Metal ocean shine straight through!
                let cx = (Float(col * 16) - camX) * scaleX + tileW * 0.5
                let v = variantAt(col, row)

                let nSea = cellAt(col, row - 1) == 3
                let sSea = cellAt(col, row + 1) == 3
                let wSea = cellAt(col - 1, row) == 3
                let eSea = cellAt(col + 1, row) == 3

                if nSea && wSea {
                    wb.sprite("hr_corner_0", x: cx, y: cy, w: tileW + 1, h: tileH + 1)
                } else if nSea && eSea {
                    wb.sprite("hr_corner_1", x: cx, y: cy, w: tileW + 1, h: tileH + 1)
                } else if sSea && wSea {
                    wb.sprite("hr_corner_2", x: cx, y: cy, w: tileW + 1, h: tileH + 1)
                } else if sSea && eSea {
                    wb.sprite("hr_corner_3", x: cx, y: cy, w: tileW + 1, h: tileH + 1)
                } else {
                    wb.sprite("hr_grass_\(v)", x: cx, y: cy, w: tileW + 1, h: tileH + 1)
                    if nSea { wb.sprite("hr_edge_0", x: cx, y: cy, w: tileW + 1, h: tileH + 1) }
                    if sSea { wb.sprite("hr_edge_1", x: cx, y: cy, w: tileW + 1, h: tileH + 1) }
                    if wSea { wb.sprite("hr_edge_2", x: cx, y: cy, w: tileW + 1, h: tileH + 1) }
                    if eSea { wb.sprite("hr_edge_3", x: cx, y: cy, w: tileW + 1, h: tileH + 1) }
                }
            }
        }

        // Pass 2a: Seamless pond & gravel bed bridges between adjacent matching cells
        for row in firstRow...lastRow {
            let cellBotWorldY = Float(JCBDiggerGame.worldHeight - (row + 1) * 32)
            let cy = (cellBotWorldY - camY) * scaleY + tileH * 0.5
            for col in firstCol...lastCol {
                let t = cellAt(col, row)
                guard t == 2 || t == 4 else { continue }
                let cx = (Float(col * 16) - camX) * scaleX + tileW * 0.5
                let fillName = (t == 2) ? "hr_gravel_fill" : "hr_marsh_fill"
                let rMatch = (cellAt(col + 1, row) == t)
                let dMatch = (cellAt(col, row + 1) == t)
                if rMatch {
                    wb.sprite(fillName, x: cx + tileW * 0.5, y: cy, w: tileW * 1.15, h: tileH * 1.08)
                }
                if dMatch {
                    wb.sprite(fillName, x: cx, y: cy - tileH * 0.5, w: tileW * 1.08, h: tileH * 1.25)
                }
                if rMatch && dMatch && cellAt(col + 1, row + 1) == t {
                    wb.sprite(fillName, x: cx + tileW * 0.5, y: cy - tileH * 0.5, w: tileW * 1.20, h: tileH * 1.25)
                }
            }
        }

        // Pass 2b: Organic 4-variant transparent-margined overlays (overlap neighboring land tiles, never float over sea)
        for row in firstRow...lastRow {
            let cellBotWorldY = Float(JCBDiggerGame.worldHeight - (row + 1) * 32)
            let cy = (cellBotWorldY - camY) * scaleY + tileH * 0.5
            for col in firstCol...lastCol {
                let tile = cellAt(col, row)
                guard tile == 1 || tile == 2 || tile == 4 || tile == 5 else { continue }
                let cx = (Float(col * 16) - camX) * scaleX + tileW * 0.5
                let v = variantAt(col, row)

                let nSea = cellAt(col, row - 1) == 3
                let sSea = cellAt(col, row + 1) == 3
                let wSea = cellAt(col - 1, row) == 3
                let eSea = cellAt(col + 1, row) == 3

                let (spriteName, scaleOX, scaleOY): (String, Float, Float)
                switch tile {
                case 1: (spriteName, scaleOX, scaleOY) = ("hr_undergrowth_\(v)", 1.22, 1.38)
                case 2: (spriteName, scaleOX, scaleOY) = ("hr_gravel_\(v)", 1.26, 1.34)
                case 4: (spriteName, scaleOX, scaleOY) = ("hr_marsh_\(v)", 1.22, 1.28)
                default: (spriteName, scaleOX, scaleOY) = ("hr_scrub_\(v)", 1.18, 1.26)
                }

                // Clamp overhang to zero on sides touching the sea so foliage/pebbles/ponds stay on the island
                let padX = tileW * (scaleOX - 1.0) * 0.5
                let padY = tileH * (scaleOY - 1.0) * 0.5
                let overL = wSea ? -14.0 : padX
                let overR = eSea ? -14.0 : padX
                let overB = sSea ? -10.0 : padY
                let overT = nSea ? -10.0 : padY

                let left = cx - tileW * 0.5 - overL
                let right = cx + tileW * 0.5 + overR
                let bot = cy - tileH * 0.5 - overB
                let top = cy + tileH * 0.5 + overT
                let drawW = max(1, right - left)
                let drawH = max(1, top - bot)
                let drawCX = (left + right) * 0.5
                let drawCY = (bot + top) * 0.5

                // Progressive clearing fades and shrinks the overlay cleanly into the grass beneath
                let cellIdx = row * JCBDiggerGame.mapWidth + col
                if cellIdx == game.clearTargetCell && game.clearProgress > 0 && (tile == 1 || tile == 2 || tile == 5) {
                    let frac = min(1.0, Float(game.clearProgress) / Float(max(1, game.clearProgressNeeded)))
                    let shrink = 1.0 - frac * 0.25
                    wb.sprite(spriteName, x: drawCX, y: drawCY, w: drawW * shrink, h: drawH * shrink,
                              color: color(1, 1, 1, 1.0 - frac * 0.85))
                } else {
                    wb.sprite(spriteName, x: drawCX, y: drawCY, w: drawW, h: drawH)
                }
            }
        }

        // 2. 3-stage sculpted earthen pits + escape countdown ring around trapped Meanies
        for holeOpt in game.holes {
            guard let hole = holeOpt else { continue }
            let hx = (Float(hole.x + 4) - camX) * scaleX
            let hy = (Float(hole.y - 8) - camY) * scaleY
            wb.sprite("hr_hole_\(min(2, max(0, hole.depth)))", x: hx, y: hy, w: 96, h: 72)
            if hole.trappedMeanieSlot != nil && hole.escapeTimer > 0 {
                let frac = Float(hole.escapeTimer) / Float(max(1, game.trapEscapeTicks))
                let pulse = 1.0 + 0.06 * sinf(animTime * (frac < 0.35 ? 16.0 : 6.0))
                let ringCol = frac < 0.35 ? color(1.0, 0.25, 0.15, 0.85, intensity: 1.35) : color(0.25, 0.96, 1.0, 0.65, intensity: 1.15)
                ab.sprite("vfx_ring", x: hx, y: hy, w: 96 * pulse, h: 68 * pulse, color: ringCol)
            }
        }

        // 3. Soft contact shadows + 3D glossy stage-tinted Meanies
        let mTint = Self.stageMeanieColors[min(Self.stageMeanieColors.count - 1, max(0, game.stage))]
        for m in game.meanies where m.status != .dead {
            let prev = game.prevMeaniePos[m.slot] ?? (m.x, m.y)
            let mxW = Float(prev.0) + Float(m.x - prev.0) * alpha
            let myW = Float(prev.1) + Float(m.y - prev.1) * alpha
            let bob = (m.status == .roaming) ? (sinf(animTime * 9.0 + Float(m.slot)) * 4.0) : 0
            let mx = (mxW + 4.0 - camX) * scaleX
            let my = (myW - 8.0 - camY) * scaleY + bob

            if case .roaming = m.status {
                wb.sprite("hr_shadow", x: mx, y: my - 22 - bob, w: 54, h: 20)
            }
            wb.sprite("hr_meanie_body", x: mx, y: my, w: 56, h: 56, color: mTint)
            wb.sprite("hr_meanie_eyes_\(m.facing.rawValue)", x: mx, y: my, w: 56, h: 56)
        }

        // 4. Hero 3D JCB 3CX + contact shadow + subtle amber roof beacon glow
        let pxW = Float(game.prevPlayerX) + Float(game.player.x - game.prevPlayerX) * alpha
        let pyW = Float(game.prevPlayerY) + Float(game.player.y - game.prevPlayerY) * alpha
        let isMoving = (game.player.x != game.prevPlayerX || game.player.y != game.prevPlayerY)
        let chug = isMoving ? (sinf(animTime * 28.0) * 1.8) : 0
        let jx = (pxW + 5.5 - camX) * scaleX
        let jy = (pyW - 11.0 - camY) * scaleY + chug
        let jKey = "hr_jcb_\(game.player.facing.rawValue)_\(game.player.frontShovelLowered ? 1 : 0)_\(game.player.rearBackhoeLowered ? 1 : 0)"

        wb.sprite("hr_shadow", x: jx, y: jy - 28 - chug, w: 126, h: 38)
        wb.sprite(jKey, x: jx, y: jy, w: 148, h: 126)

        // Subtle warm rotating amber beacon flash on cab roof
        let beaconPulse = powf(max(0, sinf(animTime * 7.0)), 4.0)
        if beaconPulse > 0.05 {
            let bOffX: Float = (game.player.facing == .left) ? 5 : ((game.player.facing == .right) ? -5 : 0)
            ab.sprite("vfx_dot", x: jx + bOffX, y: jy + 32, w: 40, h: 40,
                      color: color(1.0, 0.65, 0.12, 0.45 * beaconPulse, intensity: 1.45))
        }

        // 5. Particles (clods, exhaust puffs, water splashes, golden sparkles)
        for pt in vfx.particles {
            let px = (pt.x - camX) * scaleX
            let py = (pt.y - camY) * scaleY
            let fade = max(0, min(1, pt.life / pt.maxLife))
            let c = RGBA(pt.col.x, pt.col.y, pt.col.z, pt.col.w * fade)
            if pt.additive {
                ab.sprite(pt.sprite, x: px, y: py, w: pt.size, h: pt.size, rotation: pt.rotation, color: c)
            } else {
                wb.sprite(pt.sprite, x: px, y: py, w: pt.size, h: pt.size, rotation: pt.rotation, color: c)
            }
        }

        frame.world = wb.items
        frame.worldAdditive = ab.items
    }

    // MARK: - Title & Overlay Screens

    private func drawTitleScreen(_ p: inout PictureBatch, isHiRes: Bool) {
        if isHiRes {
            // Sunlit miniature island diorama framing over live animated ocean
            p.rect(x: 92, y: 544, w: 840, h: 138, color: color(0.03, 0.14, 0.30, 0.86))
            p.border(x: 92, y: 544, w: 840, h: 138, t: 4, color: Self.bbcYellow)
            p.text("JCB DIGGER", x: Self.picW * 0.5, y: 598, size: 70, style: .display, align: .center, color: Self.bbcYellow)
            p.text("2027 HI-RES EDITION  ·  ACORNSOFT 1984", x: Self.picW * 0.5, y: 560, size: 15, style: .mono, align: .center, color: Self.bbcWhite)

            // Lush miniature grassy island stage
            p.rect(x: 112, y: 368, w: 800, h: 14, color: color(0.92, 0.82, 0.52))
            p.rect(x: 118, y: 382, w: 788, h: 52, color: color(0.18, 0.64, 0.20))
            p.border(x: 112, y: 368, w: 800, h: 66, t: 2, color: color(0.92, 0.98, 1.0, 0.65))

            let bob = sinf(animTime * 4.0) * 3.0
            p.sprite("hr_shadow", x: 344, y: 404, w: 170, h: 36)
            p.sprite("hr_jcb_3_0_1", x: 344, y: 446 + bob, w: 204, h: 174)
            p.sprite("hr_hole_2", x: 566, y: 404, w: 118, h: 74)
            p.sprite("hr_meanie_body", x: 696, y: 438 - bob, w: 86, h: 86, color: color(1.0, 0.22, 0.92))
            p.sprite("hr_meanie_eyes_1", x: 696, y: 438 - bob, w: 86, h: 86)
        } else {
            p.rect(x: 80, y: 548, w: 864, h: 138, color: Self.bbcBlue)
            p.border(x: 80, y: 548, w: 864, h: 138, t: 4, color: Self.bbcYellow)
            p.text("JCB DIGGER", x: Self.picW * 0.5, y: 598, size: 70, style: .display, align: .center, color: Self.bbcYellow)
            p.text("ACORNSOFT  ·  BBC MICRO 1984  ·  v1.0", x: Self.picW * 0.5, y: 562, size: 15, style: .mono, align: .center, color: Self.bbcWhite)

            let tileY: Float = 412
            for c in 0..<12 {
                let tileName = (c == 0 || c == 11) ? "tile_sea" : ((c == 4 || c == 8) ? "tile_undergrowth" : "tile_grass")
                p.sprite(tileName, x: 160 + Float(c) * 64, y: tileY, w: 64, h: 32)
                if c > 0 && c < 11 {
                    p.sprite(c == 6 ? "tile_scrub" : "tile_grass", x: 160 + Float(c) * 64, y: tileY - 32, w: 64, h: 32)
                }
            }
            let bob = sinf(animTime * 4.0) * 3.0
            p.sprite("jcb_full", x: 350, y: 452 + bob, w: 192, h: 108)
            p.sprite("hole_deep", x: 560, y: 404, w: 68, h: 42)
            p.sprite("meanie_left", x: 690, y: 444 - bob, w: 64, h: 64)
        }

        // 3-column at-a-glance objective legend
        let cols: [(Float, String, String, String, RGBA)] = [
            (204, "1. CLEAR OVERGROWTH", "HOLD SHIFT + DRIVE", "+20 / +30 / +40 PTS", Self.bbcGreen),
            (512, "2. TRAP & BURY", "TAP SPACE x3, THEN SHIFT", "+100 TO +300 PTS", Self.bbcCyan),
            (820, "3. SCOOP TO SEA", "HOLD SHIFT INTO MEANIE", "DUMP IN WATER", Self.bbcYellow),
        ]
        for (cx, heading, action, reward, col) in cols {
            p.rect(x: cx - 140, y: 234, w: 280, h: 104, color: color(0.02, 0.06, 0.14, 0.90))
            p.border(x: cx - 140, y: 234, w: 280, h: 104, t: 2, color: col)
            p.text(heading, x: cx, y: 306, size: 13, style: .mono, align: .center, color: col)
            p.text(action, x: cx, y: 278, size: 11, style: .mono, align: .center, color: Self.bbcWhite)
            p.text(reward, x: cx, y: 250, size: 11, style: .mono, align: .center, color: Self.bbcYellow)
        }

        let blink = sinf(animTime * 5.0) > -0.25
        if blink {
            p.text("PRESS SPACE OR F1 TO START", x: Self.picW * 0.5, y: 162, size: 22, style: .mono, align: .center, color: Self.bbcYellow)
        }
        p.text("F5 HI-SCORES  ·  F6 CONTROLS  ·  F7 BRIEFING  ·  F12 HI-RES/BBC", x: Self.picW * 0.5, y: 108, size: 13, style: .mono, align: .center, color: Self.bbcWhite)
        p.text("ORIGINAL BY JONATHAN GRIFFITHS (1984)", x: Self.picW * 0.5, y: 66, size: 13, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawHighScoresPanel(_ p: inout PictureBatch) {
        p.rect(x: 150, y: 112, w: 724, h: 540, color: Self.panelBg)
        p.border(x: 150, y: 112, w: 724, h: 540, t: 3, color: Self.panelEdge)
        p.text("TOP EIGHT DIGGERS", x: Self.picW * 0.5, y: 590, size: 32, style: .display, align: .center, color: Self.bbcYellow)
        p.text("RANK   SCORE     STAGE   NAME", x: 220, y: 536, size: 16, style: .mono, align: .left, color: Self.bbcCyan)
        for (i, e) in game.highScores.entries.prefix(8).enumerated() {
            let y = Float(492 - i * 44)
            let line = String(format: " %d.    %06d     %2d     %@", i + 1, e.score, e.level ?? 1, e.name)
            p.text(line, x: 220, y: y, size: 18, style: .mono, align: .left, color: i == 0 ? Self.bbcYellow : Self.bbcWhite)
        }
        p.text("PRESS SPACE, ESC OR F5 TO RETURN", x: Self.picW * 0.5, y: 134, size: 14, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawHighScoreEntryPanel(_ p: inout PictureBatch) {
        p.rect(x: 172, y: 220, w: 680, h: 320, color: Self.panelBg)
        p.border(x: 172, y: 220, w: 680, h: 320, t: 3, color: Self.bbcYellow)
        p.text("CONGRATULATIONS!", x: Self.picW * 0.5, y: 472, size: 34, style: .display, align: .center, color: Self.bbcYellow)
        p.text("YOUR SCORE IS IN THE TOP EIGHT", x: Self.picW * 0.5, y: 422, size: 17, style: .mono, align: .center, color: Self.bbcCyan)
        p.text(String(format: "%06d", game.score), x: Self.picW * 0.5, y: 374, size: 28, style: .mono, align: .center, color: Self.bbcGreen)
        p.text("ENTER YOUR NAME:", x: Self.picW * 0.5, y: 324, size: 15, style: .mono, align: .center, color: Self.bbcWhite)
        p.rect(x: 280, y: 266, w: 464, h: 42, color: color(0.06, 0.08, 0.16, 1))
        p.border(x: 280, y: 266, w: 464, h: 42, t: 2, color: Self.bbcCyan)
        let cursor = sinf(animTime * 6.0) > 0 ? "_" : ""
        p.text(entryName + cursor, x: 298, y: 277, size: 20, style: .mono, align: .left, color: Self.bbcYellow)
        p.text("PRESS RETURN TO SAVE", x: Self.picW * 0.5, y: 234, size: 13, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawControlsPanel(_ p: inout PictureBatch) {
        p.rect(x: 112, y: 104, w: 800, h: 556, color: Self.panelBg)
        p.border(x: 112, y: 104, w: 800, h: 556, t: 3, color: Self.bbcCyan)
        p.text("CONTROLS", x: Self.picW * 0.5, y: 604, size: 34, style: .display, align: .center, color: Self.bbcYellow)

        let rows: [(String, String)] = [
            ("MOVE LEFT / RIGHT", "Z / X  ·  ← / →  ·  A / D"),
            ("MOVE UP / DOWN", ": / /  ·  ↑ / ↓  ·  W / S"),
            ("FRONT SHOVEL (CLEAR / FILL / SCOOP)", "HOLD SHIFT  OR  E"),
            ("REAR BACKHOE (DIG / DEEPEN PIT)", "TAP SPACE (x3 FOR DEEP PIT)"),
            ("PAUSE / RESUME", "P  ·  DELETE  ·  F2"),
            ("SOUND / MUSIC / HI-RES", "F3  ·  F4  ·  F12 (OR G)"),
            ("CONTROLLER MOVE", "D-PAD OR LEFT STICK"),
            ("CONTROLLER SHOVEL / BACKHOE", "A / X  ·  B / R1 / R2"),
        ]
        for (i, row) in rows.enumerated() {
            let y = Float(540 - i * 44)
            p.text(row.0, x: 156, y: y, size: 14, style: .mono, align: .left, color: Self.bbcCyan)
            p.text(row.1, x: 868, y: y, size: 14, style: .mono, align: .right, color: Self.bbcWhite)
        }

        let ctrlStatus = controllerSession.statusText(showNoController: true)
        p.text(ctrlStatus, x: Self.picW * 0.5, y: 162, size: 16, style: .mono, align: .center, color: Self.bbcGreen)
        p.text("PRESS SPACE, ESC OR F6 TO RETURN", x: Self.picW * 0.5, y: 124, size: 14, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawBriefingPanel(_ p: inout PictureBatch) {
        p.rect(x: 112, y: 104, w: 800, h: 556, color: Self.panelBg)
        p.border(x: 112, y: 104, w: 800, h: 556, t: 3, color: Self.bbcGreen)
        p.text("FIELD BRIEFING", x: Self.picW * 0.5, y: 604, size: 32, style: .display, align: .center, color: Self.bbcYellow)

        let lines: [(String, RGBA)] = [
            ("Clear all overgrowth across two islands while dodging Meanies.", Self.bbcWhite),
            ("TERRAIN SCORING (HOLD SHIFT + DRIVE):", Self.bbcCyan),
            ("  ·  Undergrowth            20 pts", Self.bbcGreen),
            ("  ·  Gravel / Stones        30 pts", Self.bbcGreen),
            ("  ·  Scrub / Thistles       40 pts", Self.bbcGreen),
            ("  ·  Entire Island Clear  1000 pts", Self.bbcYellow),
            ("ELIMINATING MEANIES:", Self.bbcCyan),
            ("  ·  Tap SPACE x3 to dig a deep pit with the rear backhoe.", Self.bbcWhite),
            ("  ·  When a Meanie falls in, hold SHIFT to bury it!", Self.bbcWhite),
            ("  ·  Or scoop a roaming Meanie and dump it in the sea.", Self.bbcWhite),
            ("  ·  Bury/Drown: 100 / 150 / 200 / 250 / 300 pts by stage.", Self.bbcYellow),
            ("Extra JCB life awarded once at 1,500 points (3 starting lives).", Self.bbcMagenta),
        ]
        for (i, pair) in lines.enumerated() {
            let y = Float(544 - i * 33)
            p.text(pair.0, x: 156, y: y, size: 15, style: .mono, align: .left, color: pair.1)
        }
        p.text("PRESS F7 OR ESC TO RETURN", x: Self.picW * 0.5, y: 124, size: 14, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawPausedOverlay(_ p: inout PictureBatch) {
        p.rect(x: 242, y: 274, w: 540, h: 220, color: Self.panelBg)
        p.border(x: 242, y: 274, w: 540, h: 220, t: 3, color: Self.bbcYellow)
        p.text("PAUSED", x: Self.picW * 0.5, y: 424, size: 42, style: .display, align: .center, color: Self.bbcYellow)
        switch controllerSession.pauseBanner {
        case .disconnected:
            p.text("CONTROLLER DISCONNECTED", x: Self.picW * 0.5, y: 382, size: 14, style: .mono, align: .center, color: Self.bbcRed)
        case .reconnected:
            p.text("CONTROLLER RECONNECTED", x: Self.picW * 0.5, y: 382, size: 14, style: .mono, align: .center, color: Self.bbcGreen)
        case .none:
            break
        }
        let status = controllerSession.statusText(showNoController: true)
        p.text(status, x: Self.picW * 0.5, y: 344, size: 14, style: .mono, align: .center, color: Self.bbcGreen)
        p.text("F1 / P / A: RESUME   ·   F11: END GAME", x: Self.picW * 0.5, y: 298, size: 14, style: .mono, align: .center, color: Self.bbcWhite)
    }
}

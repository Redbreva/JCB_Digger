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

    mutating func text(_ s: String, x: Float, y: Float, size: Float, style: FontStyle = .mono, align: TextAlign = .left, color: RGBA, tracking: Float = 0) {
        batch.text(s, x: px0 + x * sx, y: py0 + y * sy, size: size * sy, style: style, align: align, color: color, tracking: tracking * sx)
    }

    /// Bar with fully rounded ends, (x, y) at its bottom left.
    mutating func pill(x: Float, y: Float, w: Float, h: Float, color: RGBA) {
        let uv = batch.atlas.rect("ui_disc").uv
        let mid = (uv.x + uv.z) * 0.5
        for (px, pw, u0, u1) in [(x + h * 0.25, h * 0.5, uv.x, mid), (x + w * 0.5, w - h, mid, mid), (x + w - h * 0.25, h * 0.5, mid, uv.z)] {
            batch.items.append(SpriteInstance(posSize: SIMD4(px0 + px * sx, py0 + (y + h * 0.5) * sy, pw * sx, h * sy),
                                              uv: SIMD4(u0, uv.y, u1, uv.w), color: color, extra: .zero))
        }
    }

    /// Dark-to-clear fade from the bottom (or top) edge of the picture, so text reads over artwork.
    mutating func fade(height: Float, alpha: Float, fromTop: Bool = false) {
        let n = 48, step = height / Float(n)
        for i in 0..<n {
            let t = 1 - (Float(i) + 0.5) / Float(n)
            let y = fromTop ? GameScene.picH - Float(i + 1) * step : Float(i) * step
            rect(x: 0, y: y, w: GameScene.picW, h: step, color: JCBDiggerApp.color(0.01, 0.03, 0.08, alpha * t * t * (3 - 2 * t)))
        }
    }

    mutating func sprite(_ name: String, x: Float, y: Float, w: Float, h: Float, rotation: Float = 0, color: RGBA = RGBA(1, 1, 1, 1)) {
        batch.sprite(name, x: px0 + x * sx, y: py0 + y * sy, w: w * sx, h: h * sy, rotation: rotation, color: color)
    }
}

extension PictureBatch: BBCFrameDrawer {
    mutating func bbcRect(x: Float, y: Float, w: Float, h: Float, color: BBCRGBA) { rect(x: x, y: y, w: w, h: h, color: color) }
    mutating func bbcCenteredText(_ text: String, x: Float, y: Float, size: Float, color: BBCRGBA) {
        self.text(text, x: x, y: y, size: size, align: .center, color: color)
    }
}

/// The island behind the BBC title pages: a digger at work beside a pit, with Meanies about.
private final class TitleScene {
    let game: JCBDiggerGame

    init(highScores: JCBDiggerHighScoreStore) {
        game = JCBDiggerGame(highScores: highScores)
        pose(step: 0)
    }

    private var step = -1

    func animate(_ time: Float) {
        let now = Int(time * 6)
        if now != step { step = now; pose(step: now) }
    }

    private func pose(step: Int) {
        game._setStateForTesting(
            mode: .title, islandIndex: 0, stage: 0, round: 0, score: 0, spareLives: 2,
            player: PlayerState(x: 0x30, y: 0x90, facing: .right, frontShovelLowered: false, rearBackhoeLowered: false),
            meanies: [
                MeanieActor(slot: 1, x: 0x24, y: 0xB4, facing: .right, animTimer: step % 8, status: .roaming),
                MeanieActor(slot: 2, x: 0x46, y: 0xA0, facing: .left, animTimer: (step + 3) % 8, status: .roaming),
                MeanieActor(slot: 3, x: 0x40, y: 0x74, facing: .left, animTimer: (step + 5) % 8, status: .roaming),
            ],
            holes: [HoleState(x: 0x22, y: 0x88, depth: 2)],
            camX: 0, camY: 0
        )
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

    weak var host: GameSceneHost?
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let game: JCBDiggerGame
    let fb = Mode2Framebuffer()
    private lazy var titleScene = TitleScene(highScores: game.highScores)
    let vfx = VFXEngine()
    var controllerSession: BBCControllerSession { input.controllerSession }

    var displayMode: DisplayMode = .micro {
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
    /// Map View (F9): the whole island at once. Opening it during play pauses the game.
    private(set) var showMap = false
    private var mapPausedGame = false

    private var prevPausePressed = false
    private var prevConfirmPressed = false
    private var prevBackPressed = false
    private var exhaustTimer: Float = 0
    /// Hi-Res body centre, eased so a turn slides instead of jumping (the BBC keeps the top-left fixed).
    private var bodyCentre: SIMD2<Float>?

    init(renderer: Renderer, audio: AudioEngine, input: InputManager, game: JCBDiggerGame = JCBDiggerGame()) {
        self.renderer = renderer
        self.audio = audio
        self.input = input
        self.game = game

        if let saved = UserDefaults.standard.object(forKey: "displayMode") as? Int,
           let mode = DisplayMode(rawValue: saved) {
            self.displayMode = mode
        } else {
            self.displayMode = .micro   // Classic the first time the game is run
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

    private var isInPlay: Bool {
        game.mode == .playing || game.mode == .dying || game.mode == .islandClear || game.mode == .stageClear
    }

    func toggleMap() {
        if showMap {
            closeMap()
        } else if isInPlay || game.mode == .paused {
            mapPausedGame = isInPlay
            if isInPlay { game.togglePause() }
            showMap = true
        }
    }

    /// Back to where the map was opened from: play carries on, or the pause panel returns.
    private func closeMap() {
        showMap = false
        if mapPausedGame && game.mode == .paused {
            controllerSession.clearPauseBanner()
            game.togglePause()
        }
        mapPausedGame = false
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
        if showMap { closeMap(); return }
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
        case 9: // MAP VIEW
            toggleMap()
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
            StripKey(label: "F9", title: "MAP", status: showMap ? "ON" : "", state: showMap ? .on : (isPlaying || isPaused ? .normal : .dim)),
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
                input.dropStartButton()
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
        if showMap && game.mode != .paused { // resumed or ended with another key
            showMap = false
            mapPausedGame = false
        }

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
                let f = game.player.facing
                let c = HiResSprites.bodyCentre(f), t = HiResSprites.exhaustTip(f) * HiResSprites.worldScale
                vfx.spawnExhaustPuff(wx: Float(game.player.x) + c.x + t.x * 80 / Self.picW,
                                     wy: Float(game.player.y) + c.y + t.y * 256 / Self.pfH)
            }
        }
        let centre = HiResSprites.bodyCentre(game.player.facing)
        if let c = bodyCentre, game.mode == .playing {
            bodyCentre = c + (centre - c) * min(1, Float(dt) * 20)
        } else {
            bodyCentre = centre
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

        let onArt = isHiRes && !inGameCanvas // title scene fills the picture, so no HUD bars
        if onArt {
            buildTitleArt(frame, p)
        } else if isHiRes {
            buildHiResWorld(into: frame)
        } else {
            frame.ocean = nil
            if inGameCanvas {
                if showMap { fb.renderMap(game: game, blink: animTime.truncatingRemainder(dividingBy: 0.6) < 0.4) } else { fb.render(game: game) }
                frame.playfieldRGBA = fb.pixels
                frame.showPlayfield = true
            } else {
                // The title pages stand over a scene from the game
                titleScene.animate(animTime)
                fb.render(game: titleScene.game)
                frame.playfieldRGBA = fb.pixels
                frame.showPlayfield = true
            }
        }

        if !onArt {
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
                        p.sprite("jcb_icon", x: 76 + Float(i) * 30, y: 12, w: 28, h: 13)
                    } else {
                        p.sprite("jcb_right", x: 74 + Float(i) * 28, y: 11, w: 24, h: 14)
                    }
                }
                p.text("CLEAR \(game.clearableRemaining) · MEANIES \(game.meaniesRemaining)",
                       x: 410, y: 5, size: 12, align: .center, color: Self.bbcYellow)

                let hintText: String
                let hintColor: RGBA
                if showMap {
                    hintText = "MAP VIEW · F9 OR ESC TO RETURN"
                    hintColor = Self.bbcCyan
                } else if game.player.carriedMeanieSlot != nil {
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
                p.text("AUTHENTIC 1984 BBC MICRO MODE 2 · F12 FOR HI-RES",
                       x: Self.picW * 0.5, y: 5, size: 11, align: .center, color: Self.bbcCyan)
            }
        }

        // Overlays & Floating Score Popups
        if isHiRes && inGameCanvas && !showMap {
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
            if !showMap { drawPausedOverlay(&p) }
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

    private func buildHiResWorld(into frame: FrameData) {
        let alpha = game.tickAlpha
        let viewX = Float(game.prevCamX) + Float(game.camX - game.prevCamX) * alpha
        let viewY = Float(game.prevCamY) + Float(game.camY - game.prevCamY) * alpha
        // The map is the same world seen from four times as high, with bigger actors so they stay easy to find
        let zoomOut: Float = showMap ? 4 : 1
        let actor: Float = showMap ? 2.3 : 1
        let camX = showMap ? 0 : viewX
        let camY = showMap ? 0 : viewY

        let scaleX: Float = Self.picW / 80.0   // 12.8 pt per world X byte
        let scaleY: Float = Self.pfH / 256.0   // 2.734 pt per world Y scanline
        let tileW: Float = 16.0 * scaleX       // 204.8 pt
        let tileH: Float = 32.0 * scaleY       // 87.5 pt

        frame.worldXform = SIMD4(0, 0, 1.0 / (Self.picW * zoomOut), 1.0 / (Self.pfH * zoomOut))
        frame.ocean = OceanUniforms(
            params: SIMD4(animTime, camX * scaleX, camY * scaleY, Float(game.stage)),
            res: SIMD4(Self.picW * zoomOut, Self.pfH * zoomOut, 0, 0)
        )
        let shakeX = vfx.shakeMag > 0.1 ? (Float.random(in: -1...1) * vfx.shakeMag / Self.picW) : 0
        let shakeY = vfx.shakeMag > 0.1 ? (Float.random(in: -1...1) * vfx.shakeMag / Self.pfH) : 0
        frame.composite = CompositeUniforms(
            flash: SIMD4(vfx.flashColor.x, vfx.flashColor.y, vfx.flashColor.z, vfx.flashAlpha),
            shake: SIMD4(shakeX, shakeY, 1.18, 0.22)
        )

        var wb = SpriteBatch(atlas: renderer.atlas)
        var ab = SpriteBatch(atlas: renderer.atlas)

        func cellAt(_ col: Int, _ row: Int) -> UInt8 {
            if col < 0 || col >= JCBDiggerGame.mapWidth || row < 0 || row >= JCBDiggerGame.mapHeight { return 3 }
            return game.mapCells[row * JCBDiggerGame.mapWidth + col]
        }

        let firstCol = max(0, Int(floor(camX / 16.0)) - 1)
        let lastCol = min(JCBDiggerGame.mapWidth - 1, Int(ceil((camX + 80.0 * zoomOut) / 16.0)) + 1)
        let firstRow = max(0, Int(floor((1024.0 - (camY + 256.0 * zoomOut)) / 32.0)) - 1)
        let lastRow = min(JCBDiggerGame.mapHeight - 1, Int(ceil((1024.0 - camY) / 32.0)) + 1)

        // 1. Grass, shore, gravel beds and ponds are drawn by the backdrop shader from the map; then the
        // bushes, thistles, stones, lily pads and reeds stand on top, back to front.
        let sea = game.mapCells.map { $0 == 3 }
        frame.seaCells = sea
        let clearing = game.clearProgress > 0 ? min(1, Float(game.clearProgress) / Float(max(1, game.clearProgressNeeded))) : 0
        for (i, tile) in game.mapCells.enumerated() {
            let left: Float = i == game.clearTargetCell ? 1 - clearing * 0.5 : 1 // the bed closes over at a half
            frame.bedCells[i * 2] = tile == 2 ? UInt8(left * 255) : 0
            frame.bedCells[i * 2 + 1] = tile == 4 ? 255 : 0
        }
        if let coast = renderer.coast(for: sea)?.field {
            var pieces: [ObstaclePiece] = []
            for row in firstRow...lastRow {
                for col in firstCol...lastCol {
                    let cell = row * JCBDiggerGame.mapWidth + col
                    let tile = cellAt(col, row)
                    let same = (up: cellAt(col, row - 1) == tile, down: cellAt(col, row + 1) == tile,
                                left: cellAt(col - 1, row) == tile, right: cellAt(col + 1, row) == tile)
                    pieces += ObstaclePiece.layout(tile: tile, col: col, row: row, same: same, coast: coast,
                                                   cleared: cell == game.clearTargetCell ? clearing : 0)
                }
            }
            for p in pieces.sorted(by: { $0.y < $1.y }) {
                guard let s = HiResSprites.obstacles[p.sprite] else { continue }
                let k = HiResSprites.worldScale * p.scale
                let x = p.x - camX * scaleX
                let y = Self.pfH * 4 - p.y - camY * scaleY // map height is four screens
                if p.shadow { wb.sprite("hr_shadow", x: x + 5 * p.scale, y: y - 1, w: s.uw * k * 1.12, h: s.uw * k * 0.56) }
                wb.sprite(p.sprite, x: x + s.ox * k, y: y + s.oy * k, w: s.uw * k, h: s.uh * k)
            }
        }

        // 2. Dug pits, with any trapped Meanie scrabbling inside + escape countdown ring
        let k = HiResSprites.worldScale * actor
        for holeOpt in game.holes {
            guard let hole = holeOpt else { continue }
            let hx = (Float(hole.x + 3) - camX) * scaleX
            let hy = (Float(hole.y - 8) - camY) * scaleY
            var key = "pit_\(min(2, max(0, hole.depth)))"
            let frac = Float(hole.escapeTimer) / Float(max(1, game.trapEscapeTicks))
            if let m = game.meanies.first(where: { $0.slot == hole.trappedMeanieSlot }) {
                let step = Int(animTime * (frac < 0.35 ? 8 : 3.5)) + m.slot
                key = "pit_meanie_\(m.facing.rawValue)_\(step % 2)"
            }
            if let s = HiResSprites.pits[key] {
                wb.sprite(key, x: hx + s.ox * k, y: hy + s.oy * k, w: s.uw * k, h: s.uh * k)
            }
            if hole.trappedMeanieSlot != nil && hole.escapeTimer > 0 {
                let pulse = 1.0 + 0.06 * sinf(animTime * (frac < 0.35 ? 16.0 : 6.0))
                let ringCol = frac < 0.35 ? color(1.0, 0.25, 0.15, 0.85, intensity: 1.35) : color(0.25, 0.96, 1.0, 0.65, intensity: 1.15)
                ab.sprite("vfx_ring", x: hx, y: hy, w: 112 * pulse * actor, h: 84 * pulse * actor, color: ringCol)
            }
        }

        // 3. Soft contact shadows + 3D royal blue Meanies (trapped ones are part of their pit)
        for m in game.meanies where m.status != .dead {
            if case .trapped(let i) = m.status, game.holes.indices.contains(i), game.holes[i]?.trappedMeanieSlot == m.slot { continue }
            let prev = game.prevMeaniePos[m.slot] ?? (m.x, m.y)
            let mxW = Float(prev.0) + Float(m.x - prev.0) * alpha
            let myW = Float(prev.1) + Float(m.y - prev.1) * alpha
            let bob = (m.status == .roaming) ? (sinf(animTime * 9.0 + Float(m.slot)) * 4.0 * actor) : 0
            let mx = (mxW + 2.0 - camX) * scaleX
            let my = (myW - 8.0 - camY) * scaleY + bob

            if case .roaming = m.status {
                if showMap { mapMarker(&wb, x: mx, y: my, size: 290, phase: Float(m.slot), color: color(1.0, 0.16, 0.10)) }
                wb.sprite("hr_shadow", x: mx, y: my - 22 * actor - bob, w: 54 * actor, h: 20 * actor)
            }
            let key = "meanie_\(m.facing.rawValue)"
            if let s = HiResSprites.table[key] { wb.sprite(key, x: mx, y: my, w: s.uw * k, h: s.uh * k) }
        }

        // 4. Hero 3D JCB 3CX + contact shadow + subtle amber roof beacon glow
        let pxW = Float(game.prevPlayerX) + Float(game.player.x - game.prevPlayerX) * alpha
        let pyW = Float(game.prevPlayerY) + Float(game.player.y - game.prevPlayerY) * alpha
        let isMoving = (game.player.x != game.prevPlayerX || game.player.y != game.prevPlayerY)
        let chug = isMoving && !showMap ? (sinf(animTime * 28.0) * 1.8) : 0
        let facing = game.player.facing
        let centre = bodyCentre ?? HiResSprites.bodyCentre(facing)
        let jx = (pxW + centre.x - camX) * scaleX
        let jy = (pyW + centre.y - camY) * scaleY + chug

        if showMap {
            // The part of the island on screen during play
            let x = viewX * scaleX, y = viewY * scaleY, t: Float = 9
            let c = color(1, 1, 1, 0.8)
            wb.rect(x: x, y: y, w: Self.picW, h: t, color: c)
            wb.rect(x: x, y: y + Self.pfH - t, w: Self.picW, h: t, color: c)
            wb.rect(x: x, y: y + t, w: t, h: Self.pfH - 2 * t, color: c)
            wb.rect(x: x + Self.picW - t, y: y + t, w: t, h: Self.pfH - 2 * t, color: c)
            mapMarker(&wb, x: jx, y: jy, size: 640, phase: 0, color: color(1.0, 0.88, 0.16))
        }
        if facing == .left || facing == .right {
            wb.sprite("hr_shadow", x: jx, y: jy - 40 * actor - chug, w: 160 * actor, h: 34 * actor)
        } else {
            wb.sprite("hr_shadow", x: jx, y: jy - 8 * actor - chug, w: 116 * actor, h: 150 * actor)
        }
        for key in HiResSprites.diggerParts(facing: facing, shovelDown: game.player.frontShovelLowered, hoeDown: game.player.rearBackhoeLowered) {
            if let s = HiResSprites.table[key] {
                wb.sprite(key, x: jx + s.ox * k, y: jy + s.oy * k, w: s.uw * k, h: s.uh * k)
            }
        }

        // Subtle warm rotating amber beacon flash on cab roof
        let beaconPulse = powf(max(0, sinf(animTime * 7.0)), 4.0)
        if beaconPulse > 0.05 {
            let roof = HiResSprites.cabRoof(facing) * k
            ab.sprite("vfx_dot", x: jx + roof.x, y: jy + roof.y, w: 40 * actor, h: 40 * actor,
                      color: color(1.0, 0.65, 0.12, 0.45 * beaconPulse, intensity: 1.45))
        }

        // 5. Particles (clods, exhaust puffs, water splashes, golden sparkles)
        for pt in vfx.particles where !showMap {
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

    /// Slowly spreading ring that draws the eye to an actor on the map.
    private func mapMarker(_ b: inout SpriteBatch, x: Float, y: Float, size: Float, phase: Float, color c: RGBA) {
        let t = (animTime * 0.7 + phase * 0.37).truncatingRemainder(dividingBy: 1)
        b.sprite("vfx_ring", x: x, y: y, w: size * (0.75 + 0.45 * t), h: size * (0.75 + 0.45 * t), color: c * (1 - t))
        b.sprite("vfx_ring", x: x, y: y, w: size * 0.8, h: size * 0.8, color: c * 0.8)
    }

    // MARK: - Hi-Res title scene

    /// The 3D sunset scene behind the Hi-Res title pages: sky, set and logo drift at slightly different rates.
    private func buildTitleArt(_ frame: FrameData, _ p: PictureBatch) {
        frame.ocean = nil
        frame.showPlayfield = false
        let isFront = game.mode == .title && !showBriefing
        func art(_ x: Float, _ y: Float, _ w: Float, _ h: Float, uv: SIMD4<Float> = SIMD4(0, 1, 1, 0), color c: RGBA = RGBA(1, 1, 1, 1)) -> SpriteInstance {
            SpriteInstance(posSize: SIMD4(p.px0 + x * p.sx, p.py0 + y * p.sy, w * p.sx, h * p.sy), uv: uv, color: c, extra: .zero)
        }
        // Slow camera drift
        let push = 1.045 + 0.02 * sinf(animTime * 0.11)
        let panX = 11 * sinf(animTime * 0.07)
        let horizon: Float = 495 // sea level on the picture, from the bottom

        // Sky: the horizon is its bottom edge, tucked just behind the sea
        let skyX = Self.picW * 0.5 + panX * 0.35 + 22 * sinf(animTime * 0.021)
        let skyW: Float = 1190, skyH = skyW * 720 / 2560
        var haze = SpriteBatch(atlas: renderer.atlas)
        haze.rect(x: p.px0, y: p.py0, w: Self.picW * p.sx, h: Self.picH * p.sy, color: color(1.0, 0.84, 0.66))
        frame.titleLayers.append(PictureLayer(art: nil, items: haze.items))
        frame.titleLayers.append(PictureLayer(art: .sky, items: [art(skyX, horizon - 6 + skyH / 2, skyW, skyH)]))

        // The sun breathes a little
        let sunX = skyX + (0.79 - 0.5) * skyW, sunY = horizon - 6 + skyH * 0.10
        var glow = PictureBatch(batch: SpriteBatch(atlas: renderer.atlas), px0: p.px0, py0: p.py0, sx: p.sx, sy: p.sy)
        let breath = 1 + 0.08 * sinf(animTime * 0.8)
        glow.sprite("vfx_dot", x: sunX, y: sunY, w: 420 * breath, h: 420 * breath, color: color(1.0, 0.72, 0.36, 0.42))
        frame.titleLayers.append(PictureLayer(art: nil, additive: true, items: glow.batch.items))

        let sceneW = Self.picW * push, sceneH = Self.picH * push
        // Scaled about the horizon, so the sea stays level with the sky
        let sceneY = horizon + (Self.picH * 0.5 - horizon) * push
        frame.titleLayers.append(PictureLayer(art: .scene, items: [art(Self.picW * 0.5 + panX, sceneY, sceneW, sceneH)]))

        // Haze where the sea meets the sky (nothing on the island reaches this high)
        haze.items.removeAll(keepingCapacity: true)
        for i in -9...9 {
            let d = Float(i) / 9, a = 0.6 * expf(-d * d * 4)
            haze.rect(x: p.px0, y: p.py0 + (horizon + Float(i) * 1.5 - 0.75) * p.sy, w: Self.picW * p.sx, h: 1.5 * p.sy, color: color(1.0, 0.85, 0.68, a))
        }
        frame.titleLayers.append(PictureLayer(art: nil, items: haze.items))

        // Sunlight glinting on the water below the sun, and pollen drifting over the grass
        glow.batch.items.removeAll(keepingCapacity: true)
        func rnd(_ i: Int, _ s: Float) -> Float { let v = sinf(Float(i) * 12.9898 + s * 78.233) * 43758.547; return v - floorf(v) }
        for i in 0..<46 {
            let cycle = animTime * (0.35 + 0.5 * rnd(i, 1)) + rnd(i, 2) * 10
            let life = sinf(cycle.truncatingRemainder(dividingBy: 1) * .pi)
            let n = floorf(cycle)
            let depth = rnd(i, 3 + n * 0.013)
            let x = sunX + (rnd(i, 4 + n * 0.017) - 0.5) * (60 + 130 * depth)
            let y = horizon - 7 - depth * 52
            let s = (4 + 9 * depth) * life
            glow.sprite("vfx_dot", x: x, y: y, w: s * 2.4, h: s * 0.7, color: color(1.0, 0.86, 0.6, 0.75 * life))
        }
        for i in 0..<34 {
            let speed = 5 + 13 * rnd(i, 5)
            let x = (rnd(i, 6) * 1100 + animTime * speed).truncatingRemainder(dividingBy: 1100) - 38
            let y = 60 + rnd(i, 7) * 400 + 16 * sinf(animTime * (0.3 + 0.5 * rnd(i, 8)) + Float(i))
            let s = 4 + 9 * rnd(i, 9)
            glow.sprite("vfx_dot", x: x, y: y, w: s, h: s, color: color(1.0, 0.88, 0.55, 0.30 + 0.30 * sinf(animTime * 1.3 + Float(i) * 2.1)))
        }
        frame.titleLayers.append(PictureLayer(art: nil, additive: true, items: glow.batch.items))

        var shade = PictureBatch(batch: SpriteBatch(atlas: renderer.atlas), px0: p.px0, py0: p.py0, sx: p.sx, sy: p.sy)
        guard isFront else {
            shade.rect(x: 0, y: 0, w: Self.picW, h: Self.picH, color: color(0.01, 0.04, 0.10, 0.5))
            frame.titleLayers.append(PictureLayer(art: nil, items: shade.batch.items))
            return
        }
        shade.fade(height: 190, alpha: 0.94)
        shade.fade(height: 200, alpha: 0.30, fromTop: true)
        frame.titleLayers.append(PictureLayer(art: nil, items: shade.batch.items))

        // Logo, with a band of light sweeping across the letters every few seconds
        let logoW: Float = 880, logoH = logoW / 4, logoX = Self.picW * 0.5 - panX * 0.4, logoY: Float = 646 + 2.5 * sinf(animTime * 0.6)
        frame.titleLayers.append(PictureLayer(art: .logo, items: [art(logoX, logoY, logoW, logoH)]))
        let sweep = (animTime * 0.16 + 0.12).truncatingRemainder(dividingBy: 1) * 3.2 - 0.3
        let bands = 36, bandW: Float = 0.004
        let shine: [SpriteInstance] = (0..<bands).compactMap { i in
            let d = (Float(i) - Float(bands - 1) / 2) / (Float(bands) / 2)
            let u = sweep + d * Float(bands) * bandW / 2
            guard u > 0, u + bandW < 1 else { return nil }
            let a = expf(-d * d * 5) * 0.8
            return art(logoX + (u + bandW / 2 - 0.5) * logoW, logoY, bandW * logoW, logoH, uv: SIMD4(u, 1, u + bandW, 0), color: RGBA(a, a * 0.95, a * 0.8, 0))
        }
        frame.titleLayers.append(PictureLayer(art: .logo, additive: true, items: shine))
    }

    // MARK: - Title & Overlay Screens

    /// Pages opened from the title are nearly solid in Hi-Res, so the artwork behind doesn't compete with the text.
    private var pageBg: RGBA { displayMode == .modern ? color(0.015, 0.04, 0.08, 0.985) : Self.panelBg }

    private func drawTitleScreen(_ p: inout PictureBatch, isHiRes: Bool) {
        if isHiRes { drawHiResTitleText(&p) } else { drawBBCTitle(&p) }
    }

    private func drawHiResTitleText(_ p: inout PictureBatch) {
        let mid = Self.picW * 0.5
        let warm = color(1.0, 0.93, 0.80)

        // Start prompt: a glowing pill with the key picked out
        let pulse = 0.5 + 0.5 * sinf(animTime * 2.4)
        let by: Float = 130
        p.pill(x: mid - 156 - 3 * pulse, y: by - 4 - 3 * pulse, w: 312 + 6 * pulse, h: 48 + 6 * pulse, color: color(1.0, 0.82, 0.20, 0.20 + 0.25 * pulse))
        p.pill(x: mid - 152, y: by, w: 304, h: 40, color: color(1.0, 0.80, 0.10))
        let ink = color(0.10, 0.07, 0.02)
        p.text("PRESS", x: mid - 126, y: by + 13, size: 18, style: .ui, color: ink, tracking: 1)
        p.pill(x: mid - 56, y: by + 5, w: 86, h: 30, color: ink)
        p.text("SPACE", x: mid - 13, y: by + 14, size: 16, style: .uiHeavy, align: .center, color: color(1.0, 0.86, 0.30), tracking: 1)
        p.text("TO PLAY", x: mid + 126, y: by + 13, size: 18, style: .ui, align: .right, color: ink, tracking: 1)

        // The best three scores, and where to find the other pages
        let top = game.highScores.entries.prefix(3), first: Float = 98
        for (i, e) in top.enumerated() {
            let y = first - Float(i) * 24, c = i == 0 ? Self.bbcYellow : warm
            p.text("\(i + 1).", x: mid - 150, y: y, size: 17, style: .uiHeavy, color: c)
            p.text(e.name, x: mid - 118, y: y, size: 17, style: .uiHeavy, color: c, tracking: 0.6)
            p.text(String(format: "%06d", e.score), x: mid + 150, y: y, size: 17, style: .uiHeavy, align: .right, color: c, tracking: 0.6)
        }
        p.text("F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 BRIEFING", x: mid, y: 18, size: 13, style: .ui, align: .center,
               color: color(1.0, 0.95, 0.88, 0.8), tracking: 1)
    }

    /// The BBC title: the game's own picture, with the title, the prompt and the best three scores over it.
    private func drawBBCTitle(_ p: inout PictureBatch) {
        let mid = Self.picW * 0.5
        let y = Self.bbcYellow, w = Self.bbcWhite, r = Self.bbcRed
        TitlePanel.bbcTitle("JCB DIGGER", into: &p, cx: mid, cy: 628, width: 800, maxPixel: 13)
        BBCTitle.draw("JCB DIGGER", into: &p, cx: mid, cy: 628, width: 800, maxPixel: 13, rows: [y, y, y, y, w, r, r, r])

        func backed(_ s: String, y: Float, size: Float, color c: RGBA, shown: Bool = true) {
            TitlePanel.line(into: &p, cx: mid, y: y, width: p.batch.textWidth(s, size: size, style: .mono), size: size, style: .solid)
            if shown { p.text(s, x: mid, y: y, size: size, style: .mono, align: .center, color: c) }
        }
        backed("CLEAR THE ISLANDS.  BURY THE MEANIES.", y: 548, size: 17, color: Self.bbcCyan)
        backed("PRESS SPACE OR F1 TO PLAY", y: 272, size: 22, color: y, shown: sinf(animTime * 5.0) > -0.25)

        let top = game.highScores.entries.prefix(3), first: Float = 202
        if !top.isEmpty { TitlePanel.rows(into: &p, cx: mid, first: first, last: first - Float(top.count - 1) * 26, width: 380, style: .solid) }
        for (i, e) in top.enumerated() {
            let ry = first - Float(i) * 26
            p.text("\(i + 1).", x: mid - 166, y: ry, size: 18, color: Self.bbcCyan)
            p.text(e.name, x: mid - 126, y: ry, size: 18, color: w)
            p.text("\(e.score)", x: mid + 166, y: ry, size: 18, align: .right, color: w)
        }
        backed("F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 BRIEFING", y: 72, size: 14, color: w)
    }

    private func drawHighScoresPanel(_ p: inout PictureBatch) {
        p.rect(x: 150, y: 112, w: 724, h: 540, color: pageBg)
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
        p.rect(x: 172, y: 220, w: 680, h: 320, color: pageBg)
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
        p.rect(x: 56, y: 104, w: 912, h: 556, color: pageBg)
        p.border(x: 56, y: 104, w: 912, h: 556, t: 3, color: Self.bbcCyan)
        p.text("CONTROLS", x: Self.picW * 0.5, y: 606, size: 34, style: .display, align: .center, color: Self.bbcYellow)

        let columns: [Float] = [84, 344, 612]
        for (x, heading) in zip(columns, ["ACTION", "KEYBOARD", "CONTROLLER (PLAYSTATION / XBOX)"]) {
            p.text(heading, x: x, y: 562, size: 14, style: .mono, align: .left, color: Self.bbcYellow)
        }
        p.rect(x: 84, y: 550, w: 856, h: 2, color: Self.bbcCyan)

        let rows: [(String, String, String)] = [
            ("DRIVE", "ARROWS, WASD OR Z X : /", "D-PAD OR LEFT STICK"),
            ("SHOVEL: CLEAR/FILL/SCOOP", "HOLD SHIFT OR E", "HOLD CROSS / A  OR  SQUARE / X"),
            ("BACKHOE: DIG A PIT", "TAP SPACE (x3 = DEEP)", "TAP CIRCLE / B,  R1 / RB  OR  R2 / RT"),
            ("START / CONFIRM", "SPACE, RETURN OR F1", "CROSS / A"),
            ("PAUSE / RESUME", "P, DELETE, ESC OR F2", "OPTIONS / MENU"),
            ("CLOSE A PAGE", "ESC", "CIRCLE / B"),
            ("MAP VIEW", "F9", "-"),
            ("SOUND / MUSIC", "F3 / F4", "-"),
            ("HI-RES / BBC MICRO", "F12 OR G", "-"),
            ("END GAME", "F11", "-"),
        ]
        for (i, row) in rows.enumerated() {
            let y = Float(524 - i * 32)
            p.text(row.0, x: columns[0], y: y, size: 14, style: .mono, align: .left, color: Self.bbcCyan)
            p.text(row.1, x: columns[1], y: y, size: 14, style: .mono, align: .left, color: Self.bbcWhite)
            p.text(row.2, x: columns[2], y: y, size: 14, style: .mono, align: .left, color: row.2 == "-" ? Self.bbcMuted : Self.bbcWhite)
        }

        p.text("TO PLAY WITH A CONTROLLER, PRESS F8 ON THE TITLE OR PAUSE SCREEN", x: Self.picW * 0.5, y: 190, size: 14, style: .mono, align: .center, color: Self.bbcYellow)
        let ctrlStatus = controllerSession.statusText(showNoController: true)
        p.text("NOW USING: " + ctrlStatus, x: Self.picW * 0.5, y: 160, size: 15, style: .mono, align: .center, color: Self.bbcGreen)
        p.text("PRESS SPACE, ESC OR F6 TO RETURN", x: Self.picW * 0.5, y: 124, size: 14, style: .mono, align: .center, color: Self.bbcMuted)
    }

    private func drawBriefingPanel(_ p: inout PictureBatch) {
        p.rect(x: 112, y: 104, w: 800, h: 556, color: pageBg)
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
            ("Original game by Jonathan Griffiths, Acornsoft 1984.", Self.bbcMuted),
        ]
        for (i, pair) in lines.enumerated() {
            let y = Float(544 - i * 32)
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

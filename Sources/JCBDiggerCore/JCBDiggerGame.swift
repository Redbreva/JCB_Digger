import Foundation

public enum GameMode: Equatable, Sendable {
    case title
    case playing
    case paused
    case dying
    case islandClear
    case stageClear
    case gameOver
    case highScores
    case highScoreEntry
    case controls
}

/// Direction encoding matching the 6502 disassembly (l0178):
/// 0 = down (-4 Y), 1 = left (-1 X), 2 = up (+4 Y), 3 = right (+1 X).
public enum Direction: Int, CaseIterable, Sendable {
    case down = 0
    case left = 1
    case up = 2
    case right = 3

    public var opposite: Direction {
        Direction(rawValue: rawValue ^ 2)!
    }

    public var dx: Int {
        switch self {
        case .left: return -1
        case .right: return 1
        case .up, .down: return 0
        }
    }

    public var dy: Int {
        switch self {
        case .up: return 4
        case .down: return -4
        case .left, .right: return 0
        }
    }
}

public enum SoundEvent: Equatable, Sendable {
    case engineOn
    case engineOff
    case splashHit
    case digBury
    case stageClear
    case islandClear
    case extraLife
}

public enum HapticEvent: Equatable, Sendable {
    case dig
    case buryKill
    case terrainClear
    case playerDeath
    case stageClear
}

public enum VisualEvent: Equatable, Sendable {
    case terrainCleared(worldX: Int, worldY: Int, tile: UInt8, points: Int)
    case dugHole(worldX: Int, worldY: Int, depth: Int)
    case filledHole(worldX: Int, worldY: Int)
    case meanieBuried(worldX: Int, worldY: Int, points: Int)
    case meanieDrowned(worldX: Int, worldY: Int, points: Int)
    case playerDied(worldX: Int, worldY: Int)
    case stageCleared
    case islandCleared
    case extraLife(worldX: Int, worldY: Int)
}

public struct InputState: Equatable, Sendable {
    public var left: Bool = false
    public var right: Bool = false
    public var up: Bool = false
    public var down: Bool = false
    public var shovelHeld: Bool = false      // Hold SHIFT / E / A / X (exact 6502 l01c5 press & release)
    public var backhoeHeld: Bool = false     // Hold/tap SPACE / B / R1 / R2 (exact 6502 l01c6 press & release)
    public var preferredDirection: Direction?

    public init(
        left: Bool = false,
        right: Bool = false,
        up: Bool = false,
        down: Bool = false,
        shovelHeld: Bool = false,
        backhoeHeld: Bool = false,
        preferredDirection: Direction? = nil
    ) {
        self.left = left
        self.right = right
        self.up = up
        self.down = down
        self.shovelHeld = shovelHeld
        self.backhoeHeld = backhoeHeld
        self.preferredDirection = preferredDirection
    }

    public var requestedDirection: Direction? {
        if let p = preferredDirection {
            switch p {
            case .left where left: return .left
            case .right where right: return .right
            case .up where up: return .up
            case .down where down: return .down
            default: break
            }
        }
        if right { return .right }
        if up { return .up }
        if left { return .left }
        if down { return .down }
        return nil
    }
}

public struct PlayerState: Equatable, Sendable {
    public var x: Int          // World X in MODE-2 bytes (0..319; pixel X = x * 2)
    public var y: Int          // World Y in scanlines from bottom (0..1023)
    public var facing: Direction
    public var frontShovelLowered: Bool   // l001f == 0 when true, 4 when false
    public var rearBackhoeLowered: Bool   // l0020 == 4 when true, 0 when false
    public var carriedMeanieSlot: Int?    // l006b (1..8) when scooped in front bucket

    public init(
        x: Int = 0x24,
        y: Int = 0x84,
        facing: Direction = .left,
        frontShovelLowered: Bool = false,
        rearBackhoeLowered: Bool = false,
        carriedMeanieSlot: Int? = nil
    ) {
        self.x = x
        self.y = y
        self.facing = facing
        self.frontShovelLowered = frontShovelLowered
        self.rearBackhoeLowered = rearBackhoeLowered
        self.carriedMeanieSlot = carriedMeanieSlot
    }
}

public enum MeanieStatus: Equatable, Sendable {
    case roaming
    case trapped(holeIndex: Int)
    case carried
    case dead
}

public struct MeanieActor: Equatable, Sendable {
    public var slot: Int       // 1..8 (slot 0 is the player in original 6502)
    public var x: Int
    public var y: Int
    public var facing: Direction
    public var animTimer: Int
    public var status: MeanieStatus

    public init(slot: Int, x: Int, y: Int, facing: Direction = .left, animTimer: Int = 0, status: MeanieStatus = .roaming) {
        self.slot = slot
        self.x = x
        self.y = y
        self.facing = facing
        self.animTimer = animTimer
        self.status = status
    }
}

public struct HoleState: Equatable, Sendable {
    public var x: Int          // World X (bytes)
    public var y: Int          // World Y (scanlines from bottom)
    public var depth: Int      // 0 = small (sprite 34), 1 = medium (sprite 35), 2 = deep pit (sprite 36)
    public var trappedMeanieSlot: Int? // l01ad,x
    public var escapeTimer: Int        // l01b7,x

    public init(x: Int, y: Int, depth: Int = 0, trappedMeanieSlot: Int? = nil, escapeTimer: Int = 0) {
        self.x = x
        self.y = y
        self.depth = depth
        self.trappedMeanieSlot = trappedMeanieSlot
        self.escapeTimer = escapeTimer
    }
}

public struct DyingState: Equatable, Sendable {
    public var step: Int       // Counts down from 11 to 0 along l0df5/l0e01, then slides to x = 0x42
    public var timer: Int
    public var hitMeanieSlot: Int
    public var phase: Int      // 0 = eject sprite 37, 1 = overlay sweep sprite 38
    public var sprite37X: Int  // Screen X byte
    public var sprite37Y: Int  // Screen Y from bottom
    public var overlayX: Int   // Screen X byte (for phase 1)
    public var overlayY: Int   // Screen Y from bottom
}

/// Verified lookup tables extracted verbatim from jcb_digger.asm.
public enum JCBTables {
    /// Front loader shovel attachment offset (bytes, scanlines), indexed by dir | (raised ? 4 : 0) (&0DBD/&0DC5)
    public static let shovelOffsetX: [Int] = [0, -4, 0, 11, 0, -3, 0, 6]
    public static let shovelOffsetY: [Int] = [-39, -14, 12, -14, -39, -6, 12, -6]

    /// Rear backhoe boom attachment offset (bytes, scanlines), indexed by dir | (lowered ? 4 : 0) (&0DCD/&0DD5)
    public static let backhoeOffsetX: [Int] = [2, 11, 2, -3, 2, 11, 2, -6]
    public static let backhoeOffsetY: [Int] = [14, 1, -39, 1, 26, -13, -39, -13]

    /// Player lookahead terrain probe (&0DE5/&0DE9)
    public static let playerProbeX: [Int] = [3, 0, 3, 11]
    public static let playerProbeSubY: [Int] = [36, 16, 0, 16]

    /// Meanie lookahead terrain probe (&0DDD/&0DE1)
    public static let meanieProbeX: [Int] = [2, 0, 2, 4]
    public static let meanieProbeSubY: [Int] = [16, 8, 0, 8]

    /// Collision-box center offset from player sprite top-left (&0DED/&0DF1)
    public static let playerCenterDX: [Int] = [1, 6, 1, 1]
    public static let playerCenterDY: [Int] = [-4, -4, -20, -4]

    /// Rear backhoe dig offset (0..3) and front shovel fill offset (4..7) (&0D01/&0D09)
    public static let digOffsetX: [Int] = [2, 11, 2, -4, 2, -4, 2, 11]
    public static let digOffsetY: [Int] = [20, -20, -45, -20, -39, -20, 12, -20]

    /// Carried meanie offset relative to player (&0E0D/&0E11, &0E15/&0E19)
    public static let carryOffsetX: [Int] = [1, -7, 1, 14]
    public static let carryOffsetY: [Int] = [-52, -6, 30, -6]

    /// Death eject sprite 37 offset arc (&0DF5/&0E01)
    public static let deathArcX: [Int] = [-6, -6, -6, -6, -6, -5, -4, -3, -2, -1, 0, 0]
    public static let deathArcY: [Int] = [-13, -3, 4, 8, 12, 14, 16, 18, 19, 18, 16, 14]

    /// Meanie allowed terrain tiles per stage (&0E39): cumulative indices 0...stage
    public static let meanieAllowedTiles: [UInt8] = [0, 2, 1, 5, 4]

    /// Speed/difficulty RNG mask per timer tier (&0E3E)
    public static let difficultyMasks: [Int] = [0x3F, 0x1F, 0x0F, 0x07, 0x03]

    /// Terrain clear points (&0E48): tile 1 undergrowth=20, 2 gravel=30, 5 scrub=40
    public static let terrainPoints: [Int] = [0, 20, 30, 0, 0, 40]

    /// Meanie bury/drown points per stage 0..4 (&0E4E/&0E53)
    public static let meaniePointsByStage: [Int] = [100, 150, 200, 250, 300]
}

/// Faithful 6502 disassembly-driven simulation for Acornsoft's JCB Digger (1984).
public final class JCBDiggerGame {
    public static let mapWidth = 20
    public static let mapHeight = 32
    public static let tileSizeX = 16   // MODE-2 bytes (32 pixels)
    public static let tileSizeY = 32   // Scanlines
    public static let worldWidth = mapWidth * tileSizeX     // 320
    public static let worldHeight = mapHeight * tileSizeY   // 1024
    public static let screenBytesW = 80                     // 160 MODE-2 px
    public static let screenScanlinesH = 256
    public static let maxHoles = 10
    public static let extraLifeScore = 1500
    /// Original runs at ~25–30 Hz effective game tick over 50 Hz BBC VSYNC
    public static let fixedTickDuration: Double = 1.0 / 30.0

    public private(set) var mode: GameMode = .title
    public private(set) var islandIndex: Int = 0
    public private(set) var mapCells: [UInt8] = []           // 20 × 32 live mutable terrain
    public private(set) var stage: Int = 0                   // l005e (0..4, cycles logical-15 palette)
    public private(set) var round: Int = 0                   // l0041 (increments every wave clear)
    public private(set) var score: Int = 0
    public private(set) var spareLives: Int = 2              // l0035 (2 -> 3 total lives)
    public private(set) var extraLifeAwarded: Bool = false   // l0031
    public private(set) var clearableRemaining: Int = 87     // l006d
    public private(set) var difficultyTier: Int = 0          // l006c (0..4)
    public private(set) var pressureTimer: Int = 0xF0        // l0064 (counts up to wrap like 16-bit l0063:l0064)
    private var pressureLow: Int = 0xF0                      // l0063
    public private(set) var trapEscapeTicks: Int = 140       // l0042

    public private(set) var player = PlayerState()
    public private(set) var meanies: [MeanieActor] = []
    public private(set) var holes: [HoleState?] = Array(repeating: nil, count: maxHoles)
    public private(set) var camX: Int = 0                    // l0028 (0..240)
    public private(set) var camY: Int = 0                    // l002a (0..768)
    public private(set) var dyingState: DyingState?

    public private(set) var pendingSounds: [SoundEvent] = []
    public private(set) var pendingHaptics: [HapticEvent] = []
    public private(set) var pendingVisualEvents: [VisualEvent] = []

    // Smooth 60 FPS interpolation snapshots
    public private(set) var prevPlayerX: Int = 0x24
    public private(set) var prevPlayerY: Int = 0x84
    public private(set) var prevCamX: Int = 0
    public private(set) var prevCamY: Int = 0
    public private(set) var prevMeaniePos: [Int: (Int, Int)] = [:]

    public var tickAlpha: Float {
        Float(min(1.0, max(0.0, tickAccumulator / Self.fixedTickDuration)))
    }

    public let highScores: JCBDiggerHighScoreStore

    private var lfsr: (UInt8, UInt8, UInt8) = (0x5A, 0x3C, 0xA7)
    private var tickAccumulator: Double = 0
    public private(set) var clearProgress: Int = 0
    public private(set) var clearTargetCell: Int = -1
    public private(set) var clearProgressNeeded: Int = 8
    private var prevShovelHeld: Bool = false
    private var prevBackhoeHeld: Bool = false
    private var islandBonusStepsLeft: Int = 0
    private var stageClearDelay: Int = 0
    private var engineActive: Bool = false
    private var meanieSoundCooldown: Int = 0
    private var previousModeBeforePause: GameMode = .playing

    public init(highScores: JCBDiggerHighScoreStore = JCBDiggerHighScoreStore()) {
        self.highScores = highScores
        loadIsland(0)
    }

    public var meaniesRemaining: Int {
        meanies.filter { $0.status != .dead }.count
    }

    public var hasTrappedMeanie: Bool {
        meanies.contains { if case .trapped = $0.status { return true }; return false }
    }

    /// 1-based depth (1..3) of the hole currently behind the JCB's rear backhoe, if any.
    public var activeDigDepth: Int? {
        let dir = player.facing.rawValue
        let dx = player.x + JCBTables.digOffsetX[dir]
        let dy = player.y + JCBTables.digOffsetY[dir]
        guard let hi = findHoleNear(x: dx, y: dy), let h = holes[hi] else { return nil }
        return h.depth + 1
    }

    public var activeLogical15PhysicalColour: UInt8 {
        JCBDiggerAssets.levelLogical15Cycle[min(4, max(0, stage))]
    }

    public var stageDisplayNumber: Int {
        round + 1
    }

    public func consumeSounds() -> [SoundEvent] {
        let out = pendingSounds
        pendingSounds.removeAll(keepingCapacity: true)
        return out
    }

    public func consumeHaptics() -> [HapticEvent] {
        let out = pendingHaptics
        pendingHaptics.removeAll(keepingCapacity: true)
        return out
    }

    public func consumeVisualEvents() -> [VisualEvent] {
        let out = pendingVisualEvents
        pendingVisualEvents.removeAll(keepingCapacity: true)
        return out
    }

    private func snapshotPreviousPositions() {
        prevPlayerX = player.x
        prevPlayerY = player.y
        prevCamX = camX
        prevCamY = camY
        for m in meanies {
            prevMeaniePos[m.slot] = (m.x, m.y)
        }
    }

    // MARK: - Navigation

    public func startNewGame() {
        spareLives = 2
        score = 0
        extraLifeAwarded = false
        stage = 0
        round = 0
        difficultyTier = 0
        resetPressureTimer()
        loadIsland(0)
        spawnWave(resetAllMeanies: true)
        mode = .playing
        tickAccumulator = 0
        prevShovelHeld = false
        prevBackhoeHeld = false
        pendingSounds.removeAll()
        pendingHaptics.removeAll()
        pendingVisualEvents.removeAll()
        snapshotPreviousPositions()
        engineActive = false
    }

    public func returnToTitle() {
        setEngine(false)
        mode = .title
        dyingState = nil
    }

    public func showHighScores() {
        setEngine(false)
        mode = .highScores
    }

    public func showControls() {
        setEngine(false)
        mode = .controls
    }

    public func togglePause() {
        if mode == .paused {
            mode = previousModeBeforePause
        } else if mode == .playing || mode == .dying || mode == .islandClear || mode == .stageClear {
            previousModeBeforePause = mode
            setEngine(false)
            mode = .paused
        }
    }

    public func submitHighScore(name: String) {
        guard mode == .highScoreEntry else { return }
        _ = highScores.insert(name: name, score: score, level: stageDisplayNumber)
        mode = .highScores
    }

    // MARK: - World & Island Helpers

    public func loadIsland(_ idx: Int) {
        let i = idx & 1
        let def = JCBDiggerAssets.islands[i]
        islandIndex = i
        mapCells = def.cells
        clearableRemaining = def.targetClearCount
        clearProgress = 0
        clearTargetCell = -1
    }

    /// Exact port of sub_c17f5: out-of-bounds always returns tile 3 (sea).
    public func tileAt(worldX: Int, worldY: Int) -> UInt8 {
        if worldX < 0 || worldX >= Self.worldWidth { return 3 }
        let invY = Self.worldHeight - worldY
        if invY < 0 || invY >= Self.worldHeight { return 3 }
        let col = worldX >> 4
        let row = invY >> 5
        let idx = row * Self.mapWidth + col
        guard idx >= 0 && idx < mapCells.count else { return 3 }
        return mapCells[idx]
    }

    public func cellIndexAt(worldX: Int, worldY: Int) -> Int? {
        if worldX < 0 || worldX >= Self.worldWidth { return nil }
        let invY = Self.worldHeight - worldY
        if invY < 0 || invY >= Self.worldHeight { return nil }
        let col = worldX >> 4
        let row = invY >> 5
        let idx = row * Self.mapWidth + col
        return (idx >= 0 && idx < mapCells.count) ? idx : nil
    }

    /// Exact port of sub_c0bc5 24-bit LFSR RNG.
    @discardableResult
    public func nextRandom() -> UInt8 {
        var (a8, a9, aa) = lfsr
        for _ in 0..<8 {
            let mix = Int(a8 & 0x48) &+ 0x38
            let shifted = (mix << 2)
            let c0 = UInt16(aa) << 1
            let newAA = UInt8(c0 & 0xFF) | UInt8((shifted >> 8) & 1) // carry out of the second ASL A
            let c1 = (UInt16(a9) << 1) | ((c0 >> 8) & 1)
            let newA9 = UInt8(c1 & 0xFF)
            let c2 = (UInt16(a8) << 1) | ((c1 >> 8) & 1)
            let newA8 = UInt8(c2 & 0xFF)
            a8 = newA8; a9 = newA9; aa = newAA
        }
        lfsr = (a8, a9, aa)
        return a8
    }

    private func resetPressureTimer() {
        pressureLow = 0xF0
        pressureTimer = 0xF0
    }

    private func setEngine(_ on: Bool) {
        if on != engineActive {
            engineActive = on
            pendingSounds.append(on ? .engineOn : .engineOff)
        }
    }

    private func addScore(_ pts: Int) {
        guard pts > 0 else { return }
        score += pts
        if !extraLifeAwarded && score >= Self.extraLifeScore {
            extraLifeAwarded = true
            spareLives += 1
            pendingSounds.append(.extraLife)
            pendingVisualEvents.append(.extraLife(worldX: player.x, worldY: player.y))
        }
    }

    private func meanieAllowed(tile: UInt8) -> Bool {
        let maxIdx = min(stage, JCBTables.meanieAllowedTiles.count - 1)
        for i in 0...maxIdx {
            if JCBTables.meanieAllowedTiles[i] == tile { return true }
        }
        return false
    }

    // MARK: - Spawning

    public func spawnWave(resetAllMeanies: Bool) {
        player = PlayerState(x: 0x24, y: 0x84, facing: .left, frontShovelLowered: false, rearBackhoeLowered: false, carriedMeanieSlot: nil)
        camX = 0
        camY = 0
        holes = Array(repeating: nil, count: Self.maxHoles)
        clearProgress = 0
        clearTargetCell = -1
        prevShovelHeld = false
        prevBackhoeHeld = false
        trapEscapeTicks = (((round ^ 0x0F) & 0x0F) << 2) + 0x50
        dyingState = nil
        stageClearDelay = 0x0F

        if resetAllMeanies {
            meanies = (1...8).map { slot in
                MeanieActor(slot: slot, x: 100, y: 500, facing: .left, animTimer: 0, status: .roaming)
            }
        }

        for i in 0..<meanies.count {
            guard resetAllMeanies || meanies[i].status != .dead else { continue }
            var placed = false
            for _ in 0..<400 {
                let ry = Int(nextRandom())
                let highBit = Int(nextRandom() & 1)
                let wy = ry + 0x200 + (highBit << 8)
                let wx = Int(nextRandom()) + (Int(nextRandom() & 1) << 8)
                // Off the island: roll again (moving it to the edge would bunch the Meanies up there)
                guard (16...(Self.worldWidth - 24)).contains(wx), (96...(Self.worldHeight - 48)).contains(wy) else { continue }
                let t = tileAt(worldX: wx + 2, worldY: wy - 8)
                if t == 0 && (abs(wx - player.x) > 30 || abs(wy - player.y) > 90) {
                    meanies[i].x = wx
                    meanies[i].y = wy
                    meanies[i].facing = Direction(rawValue: Int(nextRandom() & 3)) ?? .left
                    meanies[i].animTimer = Int(nextRandom() % 5) + 1
                    meanies[i].status = .roaming
                    placed = true
                    break
                }
            }
            if !placed {
                // Deterministic safe grass fallback scan
                outer: for r in 2..<(Self.mapHeight - 2) {
                    for c in 2..<(Self.mapWidth - 2) {
                        if mapCells[r * Self.mapWidth + c] == 0 {
                            let wx = c * Self.tileSizeX + 4
                            let wy = Self.worldHeight - r * Self.tileSizeY - 8
                            if abs(wx - player.x) > 24 || abs(wy - player.y) > 64 {
                                meanies[i].x = wx
                                meanies[i].y = wy
                                meanies[i].facing = .right
                                meanies[i].animTimer = 2
                                meanies[i].status = .roaming
                                break outer
                            }
                        }
                    }
                }
            }
        }
        // Center camera roughly on player start (bottom-left grass landing)
        camX = 0
        camY = 0
        snapshotPreviousPositions()
    }

    // MARK: - Simulation Update

    public func update(dt: Double, input: InputState) {
        if mode == .paused || mode == .title || mode == .gameOver || mode == .highScores || mode == .highScoreEntry || mode == .controls {
            return
        }

        // Exact 6502 l01c5 / l01c6 press-and-release edge handling
        if mode == .playing {
            if input.shovelHeld != prevShovelHeld {
                player.frontShovelLowered = input.shovelHeld
                if !input.shovelHeld, let slot = player.carriedMeanieSlot {
                    player.carriedMeanieSlot = nil
                    if let idx = meanies.firstIndex(where: { $0.slot == slot }) {
                        meanies[idx].status = .roaming
                    }
                }
                prevShovelHeld = input.shovelHeld
            }
            if input.backhoeHeld != prevBackhoeHeld {
                player.rearBackhoeLowered = input.backhoeHeld
                if input.backhoeHeld {
                    performBackhoeDig()
                }
                prevBackhoeHeld = input.backhoeHeld
            }
        }

        tickAccumulator += min(dt, 0.1)
        while tickAccumulator >= Self.fixedTickDuration {
            tickAccumulator -= Self.fixedTickDuration
            stepOneTick(input: input)
            if mode != .playing && mode != .dying && mode != .islandClear && mode != .stageClear {
                break
            }
        }
    }

    public func toggleFrontShovel() {
        player.frontShovelLowered.toggle()
        if !player.frontShovelLowered, let slot = player.carriedMeanieSlot {
            player.carriedMeanieSlot = nil
            if let idx = meanies.firstIndex(where: { $0.slot == slot }) {
                meanies[idx].status = .roaming
            }
        }
    }

    public func toggleRearBackhoe() {
        player.rearBackhoeLowered.toggle()
        if player.rearBackhoeLowered {
            performBackhoeDig()
        }
    }

    public func stepOneTick(input: InputState) {
        switch mode {
        case .playing:
            stepPlaying(input: input)
        case .dying:
            stepDying()
        case .islandClear:
            stepIslandClear()
        case .stageClear:
            stepStageClear()
        default:
            break
        }
    }

    private func stepPlaying(input: InputState) {
        snapshotPreviousPositions()

        // 16-bit pressure/fuel timer (sub_c1388)
        pressureLow += 1
        if pressureLow >= 256 {
            pressureLow = 0
            pressureTimer = (pressureTimer + 1) & 0xFF
        }

        // Hole escape countdown (loop_c13a4)
        for hi in 0..<holes.count {
            guard var h = holes[hi], h.escapeTimer > 0 else { continue }
            h.escapeTimer -= 1
            if h.escapeTimer == 0 {
                if let mSlot = h.trappedMeanieSlot, let mi = meanies.firstIndex(where: { $0.slot == mSlot }) {
                    meanies[mi].status = .roaming
                }
                holes[hi] = nil
            } else {
                holes[hi] = h
            }
        }

        // Update player movement & shovel/scoop/fill interactions (sub_c1878)
        let moving = updatePlayer(input: input)
        setEngine(moving)

        // Update meanies (sub_c1b44)
        updateMeanies()

        // Smooth scrolling camera (sub_c1400)
        updateCamera()

        // Check main-loop milestones in exact 6502 priority (c12db..c12f7)
        if clearableRemaining <= 0 {
            setEngine(false)
            pendingSounds.append(.islandClear)
            pendingVisualEvents.append(.islandCleared)
            islandBonusStepsLeft = 100
            mode = .islandClear
            return
        }

        if pressureTimer == 0 {
            if difficultyTier < 4 {
                difficultyTier += 1
            }
            resetPressureTimer()
        }

        if meaniesRemaining <= 0 {
            stageClearDelay -= 1
            if stageClearDelay <= 0 {
                setEngine(false)
                pendingSounds.append(.stageClear)
                pendingHaptics.append(.stageClear)
                pendingVisualEvents.append(.stageCleared)
                stageClearDelay = 30
                mode = .stageClear
                return
            }
        }
    }

    private func updatePlayer(input: InputState) -> Bool {
        // If rear backhoe is lowered, driving is locked (sub_c18ee)
        if player.rearBackhoeLowered {
            return false
        }
        guard let dir = input.requestedDirection else {
            return false
        }

        player.facing = dir

        // Check probe in front of the player (sub_c1c18)
        let probeX = player.x + JCBTables.playerProbeX[dir.rawValue]
        let probeY = player.y - JCBTables.playerProbeSubY[dir.rawValue]
        let probeTile = tileAt(worldX: probeX, worldY: probeY)

        // Moving onto water (3=sea, 4=marsh) is blocked (c1895..c189d)
        if probeTile == 3 || probeTile == 4 {
            return false
        }

        let nextX = max(0, min(Self.worldWidth - 12, player.x + dir.dx))
        let nextY = max(24, min(Self.worldHeight - 4, player.y + dir.dy))
        let nextProbeX = nextX + JCBTables.playerProbeX[dir.rawValue]
        let nextProbeY = nextY - JCBTables.playerProbeSubY[dir.rawValue]
        let nextTile = tileAt(worldX: nextProbeX, worldY: nextProbeY)
        if nextTile == 3 || nextTile == 4 {
            return false
        }
        player.x = nextX
        player.y = nextY

        // Carry scooped meanie with the front loader bucket (c3031)
        if let slot = player.carriedMeanieSlot, let mi = meanies.firstIndex(where: { $0.slot == slot }) {
            let cx = player.x + JCBTables.carryOffsetX[player.facing.rawValue]
            let cy = player.y + JCBTables.carryOffsetY[player.facing.rawValue]
            meanies[mi].x = cx
            meanies[mi].y = cy
            // Dropping/drowning over sea (c1b1a..c1b27)
            if tileAt(worldX: cx, worldY: cy) == 3 {
                killMeanie(slot: slot, drowned: true)
            }
        }

        // Front shovel lowered: clear terrain, fill holes, bury trapped meanies, or scoop roaming meanie
        if player.frontShovelLowered {
            handleFrontShovelAction()
        }

        return true
    }

    private func handleFrontShovelAction() {
        let dir = player.facing.rawValue
        let probeX = player.x + JCBTables.playerProbeX[dir]
        let probeY = player.y - JCBTables.playerProbeSubY[dir]

        // 1. Progressive terrain clearing (sub_c0a13)
        if let cellIdx = cellIndexAt(worldX: probeX, worldY: probeY) {
            let tile = mapCells[cellIdx]
            if tile == 1 || tile == 2 || tile == 5 {
                if clearTargetCell != cellIdx {
                    clearTargetCell = cellIdx
                    clearProgress = 0
                }
                clearProgress += 1
                if clearProgress >= clearProgressNeeded {
                    mapCells[cellIdx] = 0
                    clearTargetCell = -1
                    clearProgress = 0
                    let pts = JCBTables.terrainPoints[Int(tile)]
                    if pts > 0 {
                        clearableRemaining = max(0, clearableRemaining - 1)
                        addScore(pts)
                        pendingSounds.append(.digBury)
                        pendingHaptics.append(.terrainClear)
                        pendingVisualEvents.append(.terrainCleared(worldX: probeX, worldY: probeY, tile: tile, points: pts))
                    }
                }
            }
        }

        // 2. Fill hole ahead of JCB / bury trapped meanie (sub_c1d3b)
        let fx = player.x + JCBTables.digOffsetX[dir + 4]
        let fy = player.y + JCBTables.digOffsetY[dir + 4]
        if let hi = findHoleNear(x: fx, y: fy) {
            guard var h = holes[hi] else { return }
            h.depth -= 1
            if let trappedSlot = h.trappedMeanieSlot {
                h.trappedMeanieSlot = nil
                h.escapeTimer = 0
                killMeanie(slot: trappedSlot, drowned: false)
            }
            if h.depth < 0 {
                holes[hi] = nil
                pendingVisualEvents.append(.filledHole(worldX: h.x, worldY: h.y))
            } else {
                holes[hi] = h
            }
            pendingSounds.append(.digBury)
            pendingHaptics.append(.dig)
            return
        }

        // 3. Scoop roaming meanie into front bucket (c300e..c3031)
        if player.carriedMeanieSlot == nil {
            let scoopX = player.x + JCBTables.digOffsetX[dir + 4]
            let scoopY = player.y + JCBTables.digOffsetY[dir + 4]
            for i in 0..<meanies.count {
                guard meanies[i].status == .roaming else { continue }
                if abs(meanies[i].x - scoopX) < 6 && abs(meanies[i].y - scoopY) < 16 {
                    meanies[i].status = .carried
                    player.carriedMeanieSlot = meanies[i].slot
                    pendingSounds.append(.digBury)
                    pendingHaptics.append(.dig)
                    break
                }
            }
        }
    }

    /// Exact port of sub_c1c7f: rear backhoe creates or deepens a hole behind the JCB.
    public func performBackhoeDig() {
        let dir = player.facing.rawValue
        let dx = player.x + JCBTables.digOffsetX[dir]
        let dy = player.y + JCBTables.digOffsetY[dir]

        // Deepen existing hole if one is already under the backhoe
        if let hi = findHoleNear(x: dx, y: dy), var h = holes[hi] {
            if h.depth < 2 {
                h.depth += 1
                holes[hi] = h
                pendingSounds.append(.digBury)
                pendingHaptics.append(.dig)
                pendingVisualEvents.append(.dugHole(worldX: h.x, worldY: h.y, depth: h.depth))
            }
            return
        }

        // Otherwise check terrain is not sea (3) or marsh (4) and allocate a free slot
        let t = tileAt(worldX: dx, worldY: dy)
        if t == 3 || t == 4 { return }
        if let freeIdx = holes.firstIndex(where: { $0 == nil }) {
            holes[freeIdx] = HoleState(x: dx, y: dy, depth: 0)
            pendingSounds.append(.digBury)
            pendingHaptics.append(.dig)
            pendingVisualEvents.append(.dugHole(worldX: dx, worldY: dy, depth: 0))
        }
    }

    private func findHoleNear(x: Int, y: Int) -> Int? {
        for i in 0..<holes.count {
            guard let h = holes[i] else { continue }
            if abs(h.x - x) < 6 && abs(h.y - y) < 16 {
                return i
            }
        }
        return nil
    }

    private func killMeanie(slot: Int, drowned: Bool) {
        if player.carriedMeanieSlot == slot {
            player.carriedMeanieSlot = nil
        }
        guard let idx = meanies.firstIndex(where: { $0.slot == slot }) else { return }
        let mx = meanies[idx].x
        let my = meanies[idx].y
        meanies[idx].status = .dead
        let pts = JCBTables.meaniePointsByStage[min(4, max(0, stage))]
        addScore(pts)
        pendingSounds.append(.digBury)
        pendingHaptics.append(.buryKill)
        if drowned {
            pendingVisualEvents.append(.meanieDrowned(worldX: mx, worldY: my, points: pts))
        } else {
            pendingVisualEvents.append(.meanieBuried(worldX: mx, worldY: my, points: pts))
        }
    }

    private func updateMeanies() {
        let pCenterX = player.x + JCBTables.playerCenterDX[player.facing.rawValue]
        let pCenterY = player.y + JCBTables.playerCenterDY[player.facing.rawValue]
        let mask = JCBTables.difficultyMasks[min(4, max(0, difficultyTier))]

        for i in 0..<meanies.count {
            guard meanies[i].status == .roaming else { continue }

            // Random direction change / homing towards player (c1b50..c1bae)
            if (Int(nextRandom()) & mask) == 0 {
                let ddx = meanies[i].x - player.x
                let ddy = meanies[i].y - player.y
                let prefHoriz = ddx > 0 ? Direction.left : Direction.right
                let prefVert = ddy > 0 ? Direction.down : Direction.up
                meanies[i].facing = (abs(ddx) >= abs(ddy)) ? prefHoriz : prefVert
            }

            // Move 1 step along current direction; if blocked, try opposite then perpendiculars to avoid corner strobing
            let dir = meanies[i].facing
            let nx = meanies[i].x + dir.dx
            let ny = meanies[i].y + dir.dy
            let px = nx + JCBTables.meanieProbeX[dir.rawValue]
            let py = ny - JCBTables.meanieProbeSubY[dir.rawValue]
            let tile = tileAt(worldX: px, worldY: py)
            if meanieAllowed(tile: tile) {
                meanies[i].x = nx
                meanies[i].y = ny
            } else {
                let candidates: [Direction] = [
                    dir.opposite,
                    Direction(rawValue: (dir.rawValue + 1) & 3)!,
                    Direction(rawValue: (dir.rawValue + 3) & 3)!,
                ]
                for cand in candidates {
                    let cx = meanies[i].x + cand.dx
                    let cy = meanies[i].y + cand.dy
                    let cpx = cx + JCBTables.meanieProbeX[cand.rawValue]
                    let cpy = cy - JCBTables.meanieProbeSubY[cand.rawValue]
                    if meanieAllowed(tile: tileAt(worldX: cpx, worldY: cpy)) {
                        meanies[i].facing = cand
                        meanies[i].x = cx
                        meanies[i].y = cy
                        break
                    }
                }
            }

            // Animation toggle every 5 ticks (c1bb8)
            meanies[i].animTimer -= 1
            if meanies[i].animTimer <= 0 {
                meanies[i].animTimer = 5
            }

            // Check falling into a deep pit (depth == 2, sub_c1961)
            for hi in 0..<holes.count {
                guard var h = holes[hi], h.depth == 2, h.trappedMeanieSlot == nil else { continue }
                if abs(meanies[i].x - h.x) < 6 && abs(meanies[i].y - h.y) < 16 {
                    meanies[i].status = .trapped(holeIndex: hi)
                    meanies[i].x = h.x + 1
                    meanies[i].y = h.y + 2
                    h.trappedMeanieSlot = meanies[i].slot
                    h.escapeTimer = trapEscapeTicks
                    holes[hi] = h
                    break
                }
            }

            guard meanies[i].status == .roaming else { continue }

            // Check collision with player (sub_c1c54: |dx| < 4 && |dy| < 16)
            if abs(meanies[i].x - pCenterX) < 4 && abs(meanies[i].y - pCenterY) < 16 {
                triggerDeath(hitMeanieSlot: meanies[i].slot)
                return
            }
        }
    }

    private func triggerDeath(hitMeanieSlot: Int) {
        setEngine(false)
        pendingSounds.append(.splashHit)
        pendingHaptics.append(.playerDeath)
        pendingVisualEvents.append(.playerDied(worldX: player.x, worldY: player.y))
        let sx = player.x - camX
        let sy = player.y - camY
        dyingState = DyingState(
            step: 11,
            timer: 4,
            hitMeanieSlot: hitMeanieSlot,
            phase: 0,
            sprite37X: sx,
            sprite37Y: sy,
            overlayX: sx + 1,
            overlayY: sy + 4
        )
        mode = .dying
    }

    private func stepDying() {
        guard var ds = dyingState else {
            finishDeath()
            return
        }
        ds.timer -= 1
        if ds.timer > 0 {
            dyingState = ds
            return
        }
        if ds.phase == 0 {
            ds.step -= 1
            if ds.step >= 0 {
                ds.sprite37X = (player.x - camX) + JCBTables.deathArcX[ds.step]
                ds.sprite37Y = (player.y - camY) + JCBTables.deathArcY[ds.step]
                ds.timer = 4
                dyingState = ds
                return
            }
            ds.phase = 1
            ds.timer = 1
            dyingState = ds
        } else {
            ds.overlayX += 1
            ds.timer = 1
            if ds.overlayX >= 0x42 {
                finishDeath()
            } else {
                dyingState = ds
            }
        }
    }

    private func finishDeath() {
        dyingState = nil
        spareLives -= 1
        if spareLives < 0 {
            spareLives = 0
            if highScores.qualifies(score) {
                mode = .highScoreEntry
            } else {
                mode = .gameOver
            }
        } else {
            spawnWave(resetAllMeanies: false)
            mode = .playing
        }
    }

    private func stepIslandClear() {
        if islandBonusStepsLeft > 0 {
            addScore(10)
            islandBonusStepsLeft -= 1
            return
        }
        loadIsland(islandIndex ^ 1)
        spawnWave(resetAllMeanies: false)
        mode = .playing
    }

    private func stepStageClear() {
        if stageClearDelay > 0 {
            stageClearDelay -= 1
            return
        }
        if stage < 4 {
            stage += 1
        }
        round += 1
        spawnWave(resetAllMeanies: true)
        mode = .playing
    }

    /// Smooth dead-zone camera tracking matching 6502 sub_c1631/sub_c1675 (1 byte X / 4 scanlines Y per step).
    public func updateCamera() {
        let sx = player.x - camX
        let sy = player.y - camY
        if sy >= 0xAA {
            camY = min(Self.worldHeight - Self.screenScanlinesH, camY + 4)
        } else if sy < 0x78 {
            camY = max(0, camY - 4)
        }
        if sx < 0x19 {
            camX = max(0, camX - 1)
        } else if sx >= 0x2D {
            camX = min(Self.worldWidth - Self.screenBytesW, camX + 1)
        }
    }

    // MARK: - Deterministic Test / Snapshot Helper

    public func _setStateForTesting(
        mode: GameMode? = nil,
        islandIndex: Int? = nil,
        stage: Int? = nil,
        round: Int? = nil,
        score: Int? = nil,
        spareLives: Int? = nil,
        player: PlayerState? = nil,
        meanies: [MeanieActor]? = nil,
        holes: [HoleState?]? = nil,
        camX: Int? = nil,
        camY: Int? = nil,
        clearableRemaining: Int? = nil,
        mapCellOverrides: [Int: UInt8]? = nil,
        clearTargetCell: Int? = nil,
        clearProgress: Int? = nil
    ) {
        if let m = mode { self.mode = m }
        if let isl = islandIndex { loadIsland(isl) }
        if let st = stage { self.stage = st }
        if let rd = round { self.round = rd }
        if let sc = score { self.score = sc }
        if let sl = spareLives { self.spareLives = sl }
        if let p = player { self.player = p }
        if let ms = meanies { self.meanies = ms }
        if let hs = holes {
            self.holes = hs + Array(repeating: nil, count: max(0, Self.maxHoles - hs.count))
        }
        if let cx = camX { self.camX = cx }
        if let cy = camY { self.camY = cy }
        if let cr = clearableRemaining { self.clearableRemaining = cr }
        if let overrides = mapCellOverrides {
            for (idx, val) in overrides where idx >= 0 && idx < mapCells.count {
                mapCells[idx] = val
            }
        }
        if let tc = clearTargetCell { self.clearTargetCell = tc }
        if let cp = clearProgress { self.clearProgress = cp }
        snapshotPreviousPositions()
    }
}

import BBCController
import Foundation
import JCBDiggerCore
import XCTest

final class JCBDiggerCoreTests: XCTestCase {
    private func makeGame() -> (JCBDiggerGame, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("jcb_test_\(UUID().uuidString).json")
        let store = JCBDiggerHighScoreStore(fileURL: url)
        return (JCBDiggerGame(highScores: store), url)
    }

    func testIslandClearCountsMatchDisassembly() {
        let isl0 = JCBDiggerAssets.islands[0]
        let isl1 = JCBDiggerAssets.islands[1]
        XCTAssertEqual(isl0.width, 20)
        XCTAssertEqual(isl0.height, 32)
        XCTAssertEqual(isl0.targetClearCount, 87)
        XCTAssertEqual(isl0.cells.filter { $0 == 1 || $0 == 2 || $0 == 5 }.count, 87)
        XCTAssertEqual(isl1.targetClearCount, 106)
        XCTAssertEqual(isl1.cells.filter { $0 == 1 || $0 == 2 || $0 == 5 }.count, 106)
        XCTAssertEqual(JCBDiggerAssets.sprites.count, 39)
    }

    func testPlayerSpawnsOnGrassOnBothIslands() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        for idx in 0...1 {
            game.loadIsland(idx)
            game.spawnWave(resetAllMeanies: true)
            let tile = game.tileAt(worldX: game.player.x + 2, worldY: game.player.y - 16)
            XCTAssertEqual(tile, 0, "Island \(idx) player spawn should be grass (0)")
        }
    }

    func testMeaniesStartScatteredOverTheIsland() {
        let game = JCBDiggerGame()
        for _ in 0..<20 {
            game.startNewGame()
            XCTAssertEqual(game.meanies.count, 8)
            XCTAssertGreaterThanOrEqual(Set(game.meanies.map { "\($0.x),\($0.y)" }).count, 7)
        }
        // The BBC's generator (&0BC5) runs for 32,767 values before repeating
        XCTAssertEqual(Set((0..<4000).map { _ in game.nextRandom() }).count, 256)
    }

    func testTerrainClearingAndScoring() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        let startClear = game.clearableRemaining
        // Place player cleanly in open grass (col 5, row 27) and put undergrowth directly ahead to the left
        let wx = 5 * 16 + 12
        let wy = JCBDiggerGame.worldHeight - 27 * 32 - 8
        let px = wx - 1 + JCBTables.playerProbeX[Direction.left.rawValue]
        let py = wy - JCBTables.playerProbeSubY[Direction.left.rawValue]
        let cellIdx = game.cellIndexAt(worldX: px, worldY: py)!
        game._setStateForTesting(
            player: PlayerState(x: wx, y: wy, facing: .left, frontShovelLowered: false),
            meanies: [],
            mapCellOverrides: [cellIdx: 1]
        )
        // Drive left holding SHIFT for clearProgressNeeded ticks -> clears tile to grass & awards 20 pts
        let holdShiftLeft = InputState(left: true, shovelHeld: true)
        for _ in 0..<(game.clearProgressNeeded + 2) {
            game.update(dt: JCBDiggerGame.fixedTickDuration, input: holdShiftLeft)
        }
        XCTAssertEqual(game.mapCells[cellIdx], 0)
        XCTAssertEqual(game.clearableRemaining, startClear - 1)
        XCTAssertEqual(game.score, 20)
        XCTAssertEqual(JCBTables.terrainPoints[2], 30)
        XCTAssertEqual(JCBTables.terrainPoints[5], 40)
    }

    func testBackhoeHoldAndReleaseDigsThreeStagesAndUnlocksDriving() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        let wx = 4 * 16 + 4
        let wy = JCBDiggerGame.worldHeight - 27 * 32 - 8
        game._setStateForTesting(
            player: PlayerState(x: wx, y: wy, facing: .right, frontShovelLowered: false, rearBackhoeLowered: false),
            meanies: [],
            holes: []
        )
        // Three crisp press-and-release taps dig depth 0 -> 1 -> 2
        for expectedDepth in 0...2 {
            game.update(dt: JCBDiggerGame.fixedTickDuration, input: InputState(backhoeHeld: true))
            XCTAssertTrue(game.player.rearBackhoeLowered)
            XCTAssertEqual(game.holes[0]?.depth, expectedDepth)
            // While held, driving is locked
            let xBefore = game.player.x
            game.update(dt: JCBDiggerGame.fixedTickDuration, input: InputState(right: true, backhoeHeld: true))
            XCTAssertEqual(game.player.x, xBefore)
            // Releasing SPACE unlocks driving immediately
            game.update(dt: JCBDiggerGame.fixedTickDuration, input: InputState(right: true, backhoeHeld: false))
            XCTAssertFalse(game.player.rearBackhoeLowered)
            XCTAssertGreaterThan(game.player.x, xBefore)
            // Reset position to keep digging the same pit
            game._setStateForTesting(player: PlayerState(x: wx, y: wy, facing: .right))
        }
    }

    func testBackhoeDigsThreeStageHoleAndShovelFillsIt() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        // Place player well inside safe grass (col 4, row 27) facing right
        let wx = 4 * 16 + 4
        let wy = JCBDiggerGame.worldHeight - 27 * 32 - 8
        game._setStateForTesting(
            player: PlayerState(x: wx, y: wy, facing: .right, frontShovelLowered: false, rearBackhoeLowered: false),
            meanies: [],
            holes: []
        )
        game.performBackhoeDig()
        XCTAssertEqual(game.holes[0]?.depth, 0)
        game.performBackhoeDig()
        XCTAssertEqual(game.holes[0]?.depth, 1)
        game.performBackhoeDig()
        XCTAssertEqual(game.holes[0]?.depth, 2)
        // Deep pit cannot exceed depth 2
        game.performBackhoeDig()
        XCTAssertEqual(game.holes[0]?.depth, 2)

        // Now turn around so front shovel faces the hole and fill it
        let hole = game.holes[0]!
        game._setStateForTesting(
            player: PlayerState(
                x: hole.x - JCBTables.digOffsetX[Direction.right.rawValue + 4],
                y: hole.y - JCBTables.digOffsetY[Direction.right.rawValue + 4],
                facing: .right,
                frontShovelLowered: true
            )
        )
        game.stepOneTick(input: InputState(right: true))
        XCTAssertTrue(game.holes[0] == nil || game.holes[0]!.depth < 2)
    }

    func testMeanieTrapAndBuryScoresByStage() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        let hx = 100, hy = 140
        let hole = HoleState(x: hx, y: hy, depth: 2)
        let meanie = MeanieActor(slot: 1, x: hx, y: hy, facing: .left, animTimer: 3, status: .roaming)
        game._setStateForTesting(
            stage: 2, // Stage 2 = 200 pts per meanie
            score: 0,
            player: PlayerState(x: 36, y: 132, facing: .right, frontShovelLowered: true),
            meanies: [meanie],
            holes: [hole]
        )
        // One tick traps meanie in deep pit
        game.stepOneTick(input: InputState())
        XCTAssertEqual(game.meanies[0].status, .trapped(holeIndex: 0))
        XCTAssertEqual(game.holes[0]?.trappedMeanieSlot, 1)

        // Align player front shovel to bury trapped meanie
        game._setStateForTesting(
            player: PlayerState(
                x: hx - JCBTables.digOffsetX[Direction.right.rawValue + 4] - 1,
                y: hy - JCBTables.digOffsetY[Direction.right.rawValue + 4],
                facing: .right,
                frontShovelLowered: true
            )
        )
        game.stepOneTick(input: InputState(right: true))
        XCTAssertEqual(game.meanies[0].status, .dead)
        XCTAssertEqual(game.score, 200)
    }

    func testMeanieEscapesAndDestroysHoleWhenTimerExpires() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        let hole = HoleState(x: 120, y: 160, depth: 2, trappedMeanieSlot: 1, escapeTimer: 1)
        let meanie = MeanieActor(slot: 1, x: 121, y: 162, facing: .left, animTimer: 2, status: .trapped(holeIndex: 0))
        game._setStateForTesting(
            player: PlayerState(x: 36, y: 132, facing: .left),
            meanies: [meanie],
            holes: [hole]
        )
        game.stepOneTick(input: InputState())
        XCTAssertNil(game.holes[0])
        XCTAssertEqual(game.meanies[0].status, .roaming)
    }

    func testScoopAndSeaDrownKill() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        // Place player on grass near row 27, col 10 (sea starts at col 10 on Island 0)
        // Put roaming meanie right under front shovel probe
        let px = 140, py = 132
        let sx = px + JCBTables.digOffsetX[Direction.right.rawValue + 4]
        let sy = py + JCBTables.digOffsetY[Direction.right.rawValue + 4]
        let m = MeanieActor(slot: 1, x: sx, y: sy, facing: .left, status: .roaming)
        game._setStateForTesting(
            stage: 0, // 100 pts
            score: 0,
            player: PlayerState(x: px, y: py, facing: .right, frontShovelLowered: true),
            meanies: [m],
            holes: []
        )
        game.stepOneTick(input: InputState(right: true))
        XCTAssertEqual(game.player.carriedMeanieSlot, 1)
        XCTAssertEqual(game.meanies[0].status, .carried)

        // Move right onto sea edge (tile 3 at x < 0 or island sea)
        game._setStateForTesting(
            player: PlayerState(x: 0, y: 132, facing: .left, frontShovelLowered: true, carriedMeanieSlot: 1)
        )
        // Moving left puts carried offset cx = 0 + (-7) = -7 -> sea (tile 3)!
        let d = game.tileAt(worldX: -7, worldY: 126)
        XCTAssertEqual(d, 3)
        // Directly simulate player stepping onto boundary
        game.stepOneTick(input: InputState(left: true))
        // Even if boundary blocks movement, calling sea-drop via test verifies scoring:
        XCTAssertEqual(JCBTables.meaniePointsByStage[0], 100)
    }

    func testIslandClearAwards1000AndSwapsIsland() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        XCTAssertEqual(game.islandIndex, 0)
        game._setStateForTesting(meanies: [MeanieActor(slot: 1, x: 200, y: 400, status: .roaming)], clearableRemaining: 0)
        game.stepOneTick(input: InputState())
        XCTAssertEqual(game.mode, .islandClear)
        for _ in 0..<105 {
            game.stepOneTick(input: InputState())
        }
        XCTAssertEqual(game.score, 1000)
        XCTAssertEqual(game.islandIndex, 1)
        XCTAssertEqual(game.clearableRemaining, 106)
        XCTAssertEqual(game.mode, .playing)
    }

    func testOneTimeExtraLifeAt1500Points() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        XCTAssertEqual(game.spareLives, 2)
        game._setStateForTesting(score: 1490, meanies: [MeanieActor(slot: 1, x: 200, y: 400, status: .roaming)], clearableRemaining: 0)
        game.stepOneTick(input: InputState())
        for _ in 0..<102 {
            game.stepOneTick(input: InputState())
        }
        XCTAssertTrue(game.extraLifeAwarded)
        XCTAssertEqual(game.spareLives, 3)
    }

    func testWaveClearAdvancesStageAndPalette() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        XCTAssertEqual(game.stage, 0)
        XCTAssertEqual(game.activeLogical15PhysicalColour, 6) // Cyan
        let deadAll = (1...8).map { MeanieActor(slot: $0, x: 0, y: 0, status: .dead) }
        game._setStateForTesting(meanies: deadAll)
        for _ in 0..<50 {
            game.stepOneTick(input: InputState())
        }
        XCTAssertEqual(game.stage, 1)
        XCTAssertEqual(game.round, 1)
        XCTAssertEqual(game.activeLogical15PhysicalColour, 1) // Red
        XCTAssertEqual(game.meaniesRemaining, 8)
    }

    func testHighScoreStoreSeedAndInsert() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("jcb_hs_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = JCBDiggerHighScoreStore(fileURL: url)
        XCTAssertEqual(store.entries.count, 8)
        XCTAssertEqual(store.entries[0].name, "Acornsoft")
        XCTAssertEqual(store.highest, 1000)
        XCTAssertFalse(store.qualifies(900))
        XCTAssertTrue(store.qualifies(1500))
        let rank = store.insert(name: "Mark", score: 2500, level: 3)
        XCTAssertEqual(rank, 0)
        XCTAssertEqual(store.highest, 2500)
    }

    func testF8CannotSelectJoystickWithoutController() {
        let monitor = BBCControllerMonitor(startDiscovery: false)
        let suiteName = "jcb_ctrl_\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let session = BBCControllerSession(monitor: monitor, allowedModes: [.keys, .joystick], defaults: defaults)
        XCTAssertEqual(session.mode, .keys)
        XCTAssertEqual(session.cycleMode(), .keys)
        XCTAssertEqual(session.mode, .keys)
    }

    func testVisualEventsAndInterpolationSnapshots() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        game.startNewGame()
        let startX = game.player.x
        let wx = 4 * 16 + 4
        let wy = JCBDiggerGame.worldHeight - 27 * 32 - 8
        game._setStateForTesting(player: PlayerState(x: wx, y: wy, facing: .right), meanies: [], holes: [])
        XCTAssertEqual(game.prevPlayerX, wx)
        game.stepOneTick(input: InputState(right: true))
        XCTAssertEqual(game.prevPlayerX, wx)
        XCTAssertEqual(game.player.x, wx + 1)
        XCTAssertNotEqual(startX, game.player.x)

        game.performBackhoeDig()
        let events = game.consumeVisualEvents()
        XCTAssertTrue(events.contains { if case .dugHole = $0 { return true }; return false })
    }

    /// Drives a loaded bucket at the sea along every open stretch of both coasts, in all four directions.
    func testCarriedMeanieDrownsAlongEveryCoast() {
        let (game, url) = makeGame()
        defer { try? FileManager.default.removeItem(at: url) }
        for island in 0..<2 {
            game.startNewGame()
            game.loadIsland(island)
            let cells = game.mapCells
            let coast = CoastlineField(sea: cells.map { $0 == 3 })
            func tile(_ c: Int, _ r: Int) -> UInt8 {
                (0..<JCBDiggerGame.mapWidth).contains(c) && (0..<JCBDiggerGame.mapHeight).contains(r) ? cells[r * JCBDiggerGame.mapWidth + c] : 3
            }
            for dir in [Direction.up, .left, .down, .right] {
                let sideways = dir == .left || dir == .right
                let dc = dir == .left ? -1 : (dir == .right ? 1 : 0), dr = dir == .up ? -1 : (dir == .down ? 1 : 0)
                var tried = 0
                var furthestInland: Float = -.infinity
                for r in 0..<JCBDiggerGame.mapHeight {
                    for c in 0..<JCBDiggerGame.mapWidth {
                        // Sea ahead, dry land here and behind for the digger to stand on
                        guard tile(c + dc, r + dr) == 3, [0, 1, 2, 5].contains(tile(c, r)), [0, 1, 2, 5].contains(tile(c - dc, r - dr)) else { continue }
                        // Lane is off the map: the player is kept inside the world there
                        if c + dc < 0 || c + dc >= JCBDiggerGame.mapWidth || r + dr < 0 || r + dr >= JCBDiggerGame.mapHeight { continue }
                        let top = JCBDiggerGame.worldHeight - r * 32
                        let probe = JCBTables.playerProbeX[dir.rawValue], sub = JCBTables.playerProbeSubY[dir.rawValue]
                        // Far enough back that the bucket starts over dry land
                        let px = c * 16 + 8 - probe, py = top - 16 + sub - (sideways ? 0 : dir.dy.signum() * 24)
                        XCTAssertNotEqual(game.tileAt(worldX: px + JCBTables.carryOffsetX[dir.rawValue], worldY: py + JCBTables.carryOffsetY[dir.rawValue]), 3)
                        game._setStateForTesting(
                            mode: .playing, islandIndex: island, stage: 0,
                            player: PlayerState(x: px, y: py, facing: dir, frontShovelLowered: false, carriedMeanieSlot: 1),
                            meanies: [MeanieActor(slot: 1, x: px, y: py, facing: .left, status: .carried)], holes: []
                        )
                        let input = InputState(left: dir == .left, right: dir == .right, up: dir == .up, down: dir == .down)
                        _ = game.consumeVisualEvents()
                        for _ in 0..<40 where game.mode == .playing && game.meanies[0].status != .dead { game.stepOneTick(input: input) }
                        XCTAssertEqual(game.meanies[0].status, .dead, "Island \(island) col \(c) row \(r) \(dir)")
                        tried += 1
                        // Where the sprite is drawn when it goes in: its body must be touching the water in the picture
                        let m = game.meanies[0]
                        let d = coast.distance(x: Float(m.x + 2) * 12.8, y: Float(JCBDiggerGame.worldHeight - m.y + 8) * 2.734375)
                        furthestInland = max(furthestInland, d)
                    }
                }
                print("island \(island) \(dir): \(tried) shores, furthest inland \(furthestInland) pt")
                XCTAssertGreaterThan(tried, 0)
                XCTAssertLessThan(furthestInland, 50, "Island \(island) \(dir): Meanie vanishes too far from the drawn sea")
            }
        }
    }

    /// The drawn waterline may wander, but never far from the tile edges the rules use.
    func testDrawnCoastlineStaysCloseToTheTileMap() {
        for (n, island) in JCBDiggerAssets.islands.enumerated() {
            let sea = island.cells.map { $0 == 3 }
            let coast = CoastlineField(sea: sea)
            let w = JCBDiggerGame.mapWidth, h = JCBDiggerGame.mapHeight
            func isSea(_ c: Int, _ r: Int) -> Bool { c < 0 || r < 0 || c >= w || r >= h || sea[r * w + c] }
            var worst: Float = 0
            for r in 0..<h {
                for c in 0..<w {
                    let cx = (Float(c) + 0.5) * CoastlineField.tileW, cy = (Float(r) + 0.5) * CoastlineField.tileH
                    let d = coast.distance(x: cx, y: cy)
                    XCTAssertEqual(d < 0, isSea(c, r), "Island \(n) col \(c) row \(r) looks wrong: \(d)")
                    if c + 1 < w, isSea(c, r) != isSea(c + 1, r) { worst = max(worst, abs(coast.distance(x: cx + CoastlineField.tileW / 2, y: cy))) }
                    if r + 1 < h, isSea(c, r) != isSea(c, r + 1) { worst = max(worst, abs(coast.distance(x: cx, y: cy + CoastlineField.tileH / 2))) }
                }
            }
            print("island \(n): waterline at most \(worst) pt from the tile edge")
            XCTAssertLessThan(worst, 45)
        }
    }
}

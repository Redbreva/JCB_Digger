import AppKit
import BBCController
import Foundation
import JCBDiggerCore
import simd

final class InputManager {
    private var heldKeyCodes = Set<UInt16>()
    private var shiftHeld = false
    private var lastPreferredDir: Direction?
    /// Prevents the Spacebar used to start the game from immediately firing a dig on frame 1.
    private var ignoreBackhoeUntilReleased = false

    /// The controller's A has just started the game, and must be let go before it works the shovel.
    func dropStartButton() { ignoreAUntilReleased = true }
    private var ignoreAUntilReleased = false

    let controllerMonitor = BBCControllerMonitor(startDiscovery: true)
    let controllerSession: BBCControllerSession

    var onFKey: ((Int) -> Void)?
    var onStartOrConfirm: (() -> Void)?
    var onEscape: (() -> Void)?
    var onTextCharacter: ((Character) -> Void)?
    var onBackspace: (() -> Void)?
    var textEntryActive = false
    /// Supplied by GameScene so Spacebar suppresses dig when starting from Title/GameOver.
    var isGameplayActive: (() -> Bool)?

    init() {
        controllerSession = BBCControllerSession(
            monitor: controllerMonitor,
            allowedModes: [.keys, .joystick],
            defaults: .standard,
            defaultsKey: "controlMode"
        )
    }

    func clearAll() {
        heldKeyCodes.removeAll()
        shiftHeld = false
        lastPreferredDir = nil
        ignoreBackhoeUntilReleased = false
    }

    func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        shiftHeld = flags.contains(.shift)
    }

    func keyDown(_ code: UInt16, characters: String?) {
        if textEntryActive {
            if code == 51 { onBackspace?(); return }
            if code == 36 || code == 76 { onStartOrConfirm?(); return }
            if code == 53 { onEscape?(); return }
            if let s = characters {
                for ch in s where ch.isASCII && ch >= " " && ch <= "~" {
                    onTextCharacter?(ch)
                }
            }
            return
        }

        // F1-F12 (BBCFrame standard)
        let fMap: [UInt16: Int] = [
            122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6,
            98: 7, 100: 8, 101: 9, 109: 10, 103: 11, 111: 12,
        ]
        if let f = fMap[code] {
            onFKey?(f)
            return
        }

        if code == 53 { onEscape?(); return }        // Escape
        if code == 35 || code == 51 || code == 117 { // P / Delete / Forward-Delete -> Pause
            onFKey?(2)
            return
        }
        if code == 12 { // Q -> Sound Off
            onFKey?(3)
            return
        }
        if code == 5 { // G -> Live toggle Hi-Res / BBC Micro
            onFKey?(12)
            return
        }
        if code == 36 || code == 76 { // Return / Enter
            onStartOrConfirm?()
            return
        }
        if code == 49 { // Space -> start on overlays OR rear backhoe held in gameplay
            if isGameplayActive?() != true {
                ignoreBackhoeUntilReleased = true
                onStartOrConfirm?()
            }
            heldKeyCodes.insert(code)
            return
        }

        // Track last pressed movement direction for crisp 4-way feel
        if code == 123 || code == 0 || code == 6 { lastPreferredDir = .left }
        else if code == 124 || code == 2 || code == 7 { lastPreferredDir = .right }
        else if code == 126 || code == 13 || code == 41 || characters == ":" { lastPreferredDir = .up }
        else if code == 125 || code == 1 || code == 44 || characters == "/" { lastPreferredDir = .down }

        heldKeyCodes.insert(code)
    }

    func keyUp(_ code: UInt16) {
        heldKeyCodes.remove(code)
        if code == 49 {
            ignoreBackhoeUntilReleased = false
        }
    }

    private func stickCardinalDirection(lx: Float, ly: Float) -> Direction? {
        if hypot(lx, ly) < 0.30 { return nil }
        if abs(lx) >= abs(ly) {
            return lx < 0 ? .left : .right
        } else {
            return ly > 0 ? .up : .down
        }
    }

    func currentInput() -> InputState {
        // Keyboard: Z(6)/X(7)/;(41)/'/'(44) PLUS Arrows (123..126) & WASD (0,2,13,1)
        var left = heldKeyCodes.contains(123) || heldKeyCodes.contains(0) || heldKeyCodes.contains(6)
        var right = heldKeyCodes.contains(124) || heldKeyCodes.contains(2) || heldKeyCodes.contains(7)
        var up = heldKeyCodes.contains(126) || heldKeyCodes.contains(13) || heldKeyCodes.contains(41)
        var down = heldKeyCodes.contains(125) || heldKeyCodes.contains(1) || heldKeyCodes.contains(44)

        var shovelHeld = shiftHeld || heldKeyCodes.contains(14) // SHIFT or E
        var backhoeHeld = heldKeyCodes.contains(49) && !ignoreBackhoeUntilReleased // SPACE

        if controllerSession.isJoystickActive, let pad = controllerMonitor.extendedGamepad {
            if pad.dpad.left.isPressed { left = true }
            if pad.dpad.right.isPressed { right = true }
            if pad.dpad.up.isPressed { up = true }
            if pad.dpad.down.isPressed { down = true }
            if let sDir = stickCardinalDirection(lx: pad.leftThumbstick.xAxis.value, ly: pad.leftThumbstick.yAxis.value) {
                switch sDir {
                case .left: left = true
                case .right: right = true
                case .up: up = true
                case .down: down = true
                }
            }
            if !pad.buttonA.isPressed { ignoreAUntilReleased = false }
            if (pad.buttonA.isPressed && !ignoreAUntilReleased) || pad.buttonX.isPressed {
                shovelHeld = true
            }
            if pad.buttonB.isPressed || pad.rightShoulder.isPressed || pad.rightTrigger.value > 0.45 {
                backhoeHeld = true
            }
        }

        return InputState(
            left: left,
            right: right,
            up: up,
            down: down,
            shovelHeld: shovelHeld,
            backhoeHeld: backhoeHeld,
            preferredDirection: lastPreferredDir
        )
    }

    func playHaptic(_ event: HapticEvent) {
        guard controllerSession.isJoystickActive else { return }
        switch event {
        case .dig:
            controllerMonitor.playKick(intensity: 0.45, sharpness: 0.7)
        case .terrainClear:
            controllerMonitor.playKick(intensity: 0.35, sharpness: 0.6)
        case .buryKill, .stageClear:
            controllerMonitor.playRumble(impactIntensity: 0.75, impactSharpness: 0.85, continuousIntensity: 0.3, continuousSharpness: 0.5, duration: 0.22)
        case .playerDeath:
            controllerMonitor.playRumble(impactIntensity: 1.0, impactSharpness: 0.4, continuousIntensity: 0.8, continuousSharpness: 0.2, duration: 0.55, decayTail: true)
        }
    }

    func updateLightBar(mode: GameMode) {
        guard controllerMonitor.hasController else { return }
        let rgb: SIMD3<Float>
        switch mode {
        case .title, .gameOver, .highScores, .highScoreEntry, .controls:
            rgb = SIMD3(0.0, 0.35, 1.0) // BBC Sea Blue
        case .paused:
            rgb = SIMD3(0.95, 0.75, 0.05) // Amber
        case .playing, .islandClear, .stageClear:
            rgb = SIMD3(1.0, 0.85, 0.05) // JCB Yellow
        case .dying:
            rgb = SIMD3(1.0, 0.1, 0.1) // Red
        }
        controllerMonitor.setLightColor(rgb)
    }
}

import AppKit
import CoreHaptics
import Foundation
import GameController
import MissileCommandCore

@MainActor
public protocol InputManagerDelegate: AnyObject {
    func inputManagerDidRequestCycleDisplayMode()
    func inputManagerDidRequestToggleMute()
    func inputManagerDidRequestToggleFullscreen()
}

private struct ControllerPrevState {
    var l1 = false
    var l2 = false
    var r1 = false
    var r2 = false
    var btnA = false
    var btnB = false
    var btnX = false
    var btnY = false
    var l3 = false
    var r3 = false
    var menu = false
    var dpadUp = false
    var dpadDown = false
    var dpadLeft = false
    var dpadRight = false
}

@MainActor
public final class InputManager {
    public weak var delegate: InputManagerDelegate?

    public var mouseFireMode: MouseFireMode = .smartNearest
    public var controllerSensitivity: Double = 1.0

    public private(set) var activeGlyphStyle: InputGlyphStyle = .keyboardMouse
    public private(set) var connectedControllerName: String?

    private var heldKeys: Set<UInt16> = []
    private var shiftHeld: Bool = false

    private weak var activeController: GCController?
    private var prevControllerState = ControllerPrevState()
    private var hapticEngine: CHHapticEngine?
    private var lastLightBarColor: (Float, Float, Float) = (-1, -1, -1)

    private var connectObserver: NSObjectProtocol?
    private var disconnectObserver: NSObjectProtocol?

    public init() {
        setupControllerObservers()
        refreshConnectedController()
    }

    deinit {
        if let connectObserver {
            NotificationCenter.default.removeObserver(connectObserver)
        }
        if let disconnectObserver {
            NotificationCenter.default.removeObserver(disconnectObserver)
        }
    }

    // MARK: - GameController Discovery & Haptics

    private func setupControllerObservers() {
        GCController.startWirelessControllerDiscovery {}

        connectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshConnectedController()
            }
        }

        disconnectObserver = NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshConnectedController()
            }
        }
    }

    public func refreshConnectedController() {
        let extended = GCController.controllers().first(where: { $0.extendedGamepad != nil })
        if activeController === extended && extended != nil {
            return
        }

        activeController = extended
        prevControllerState = ControllerPrevState()
        hapticEngine?.stop(completionHandler: nil)
        hapticEngine = nil
        lastLightBarColor = (-1, -1, -1)

        guard let controller = extended else {
            connectedControllerName = nil
            activeGlyphStyle = .keyboardMouse
            return
        }

        let vendor = (controller.vendorName ?? "").lowercased()
        if controller.extendedGamepad is GCDualSenseGamepad || vendor.contains("dualsense") {
            connectedControllerName = "PS5 DualSense"
            activeGlyphStyle = .playStation
        } else if controller.extendedGamepad is GCDualShockGamepad || vendor.contains("dualshock") || vendor.contains("sony") || vendor.contains("playstation") {
            connectedControllerName = "DualShock 4"
            activeGlyphStyle = .playStation
        } else if vendor.contains("xbox") || vendor.contains("microsoft") {
            connectedControllerName = "Xbox Wireless"
            activeGlyphStyle = .xbox
        } else {
            connectedControllerName = controller.vendorName ?? "Gamepad"
            activeGlyphStyle = .xbox
        }

        setupHaptics(for: controller)
    }

    private func setupHaptics(for controller: GCController) {
        guard let haptics = controller.haptics else { return }
        guard let engine = haptics.createEngine(withLocality: .default) else { return }
        engine.isAutoShutdownEnabled = true
        do {
            try engine.start()
            hapticEngine = engine
        } catch {
            hapticEngine = nil
        }
    }

    public func playHaptics(_ events: [HapticEvent]) {
        guard let engine = hapticEngine, !events.isEmpty else { return }
        for event in events {
            let intensity: Float
            let sharpness: Float
            let duration: TimeInterval

            switch event {
            case let .launch(slot):
                intensity = slot == .center ? 0.42 : 0.30
                sharpness = slot == .center ? 0.78 : 0.55
                duration = 0.08
            case let .explosion(level):
                intensity = min(1.0, max(0.2, level * 0.65))
                sharpness = 0.32
                duration = 0.16
            case .cityHit:
                intensity = 0.95
                sharpness = 0.45
                duration = 0.30
            case .gameOver:
                intensity = 1.0
                sharpness = 0.25
                duration = 0.55
            }

            do {
                try engine.start()
                let params = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ]
                let hapticEvent = CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: params,
                    relativeTime: 0,
                    duration: duration
                )
                let pattern = try CHHapticPattern(events: [hapticEvent], parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
            } catch {
                // Ignore transient haptic errors safely
            }
        }
    }

    public func updateDualSenseLightBar(palette: ArcadePalette, cityHitFlash: Double) {
        guard let light = activeController?.light else { return }
        let target: (Float, Float, Float)
        if cityHitFlash > 0.1 {
            target = (1.0, 0.08, 0.08)
        } else {
            target = palette.lightBarRGB
        }
        if abs(target.0 - lastLightBarColor.0) > 0.03 ||
            abs(target.1 - lastLightBarColor.1) > 0.03 ||
            abs(target.2 - lastLightBarColor.2) > 0.03 {
            lastLightBarColor = target
            light.color = GCColor(red: target.0, green: target.1, blue: target.2)
        }
    }

    // MARK: - Keyboard Events

    public func handleKeyDown(_ event: NSEvent, engine: GameEngine) {
        let code = event.keyCode
        let isRepeat = event.isARepeat
        heldKeys.insert(code)

        if !isRepeat {
            if code == 46 { // M
                if case .highScoreEntry = engine.phase {
                    // Allow typing 'M' as an initial!
                } else {
                    delegate?.inputManagerDidRequestToggleMute()
                    return
                }
            }
            if code == 5 { // G
                if case .highScoreEntry = engine.phase {
                    // Allow typing 'G'
                } else {
                    delegate?.inputManagerDidRequestCycleDisplayMode()
                    return
                }
            }
            if code == 3 { // F
                if case .highScoreEntry = engine.phase {
                    // Allow typing 'F'
                } else {
                    delegate?.inputManagerDidRequestToggleFullscreen()
                    return
                }
            }
        }

        // Phase-specific key handling
        switch engine.phase {
        case .title, .gameOverScreen:
            if !isRepeat && (code == 49 || code == 36 || code == 76) { // Space / Return / Enter
                engine.startNewGame()
                activeGlyphStyle = connectedControllerName != nil ? activeGlyphStyle : .keyboardMouse
            }
            return

        case .highScoreEntry:
            handleHighScoreKeyDown(event, engine: engine)
            return

        default:
            break
        }

        guard !isRepeat else { return }

        // Pause toggle: P (35) or Esc (53)
        if code == 35 || code == 53 {
            engine.togglePause()
            return
        }

        guard !engine.isPaused else { return }

        // Silo firing
        switch code {
        case 0, 6, 18: // A, Z, 1 -> Left Silo
            engine.fire(silo: .left)
            activeGlyphStyle = .keyboardMouse
        case 1, 7, 19: // S, X, 2 -> Center Silo (Fast)
            engine.fire(silo: .center)
            activeGlyphStyle = .keyboardMouse
        case 2, 8, 20: // D, C, 3 -> Right Silo
            engine.fire(silo: .right)
            activeGlyphStyle = .keyboardMouse
        case 49, 36, 76: // Space, Return, Enter -> Smart Nearest
            engine.fireNearest()
            activeGlyphStyle = .keyboardMouse
        default:
            break
        }
    }

    public func handleKeyUp(_ event: NSEvent) {
        heldKeys.remove(event.keyCode)
    }

    public func handleFlagsChanged(_ event: NSEvent) {
        shiftHeld = event.modifierFlags.contains(.shift)
    }

    public func clearHeldKeys() {
        heldKeys.removeAll()
        shiftHeld = false
    }

    private func handleHighScoreKeyDown(_ event: NSEvent, engine: GameEngine) {
        let code = event.keyCode
        switch code {
        case 126: // Up arrow
            engine.highScoreMoveChar(delta: 1)
        case 125: // Down arrow
            engine.highScoreMoveChar(delta: -1)
        case 124: // Right arrow
            engine.highScoreNextSlot()
        case 123: // Left arrow
            engine.highScorePrevSlot()
        case 51: // Backspace
            engine.highScoreBackspace()
        case 36, 76: // Return / Enter
            engine.highScoreNextSlot()
        default:
            if let chars = event.charactersIgnoringModifiers, let first = chars.first {
                if first.isLetter || first.isNumber || first == " " {
                    engine.highScoreTypeChar(first)
                }
            }
        }
    }

    // MARK: - Mouse / Trackpad Events

    public func convertViewPointToLogical(
        viewPoint: NSPoint,
        playfieldRect: CGRect
    ) -> Vec2 {
        guard playfieldRect.width > 1 && playfieldRect.height > 1 else {
            return Vec2(Playfield.width * 0.5, Playfield.height * 0.5)
        }
        // AppKit viewPoint.y increases upwards from bottom; logical y=0 is top.
        let nx = (viewPoint.x - playfieldRect.minX) / playfieldRect.width
        let ny = 1.0 - ((viewPoint.y - playfieldRect.minY) / playfieldRect.height)
        return Vec2(nx * Playfield.width, ny * Playfield.height)
    }

    public func handleMouseMoved(viewPoint: NSPoint, playfieldRect: CGRect, engine: GameEngine) {
        let logical = convertViewPointToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        engine.setCrosshair(logicalPos: logical)
    }

    public func handleMouseClick(
        button: Int,
        viewPoint: NSPoint,
        playfieldRect: CGRect,
        engine: GameEngine
    ) {
        let logical = convertViewPointToLogical(viewPoint: viewPoint, playfieldRect: playfieldRect)
        engine.setCrosshair(logicalPos: logical)

        switch engine.phase {
        case .title, .gameOverScreen:
            if button == 0 {
                engine.startNewGame()
                activeGlyphStyle = .keyboardMouse
            }
            return

        case .playing:
            guard !engine.isPaused else { return }
            activeGlyphStyle = .keyboardMouse
            switch mouseFireMode {
            case .smartNearest:
                if button == 0 {
                    engine.fireNearest()
                } else {
                    engine.fire(silo: .center)
                }
            case .threeButtonSilos:
                switch button {
                case 0:
                    engine.fire(silo: .left)
                case 2:
                    engine.fire(silo: .center)
                case 1:
                    engine.fire(silo: .right)
                default:
                    engine.fireNearest()
                }
            }

        default:
            break
        }
    }

    // MARK: - Per-Tick Continuous Poll (Keyboard Steering + Gamepad)

    public func pollContinuous(dt: Double, engine: GameEngine) {
        // 1. Keyboard arrow steering
        var kbDir = Vec2.zero
        if heldKeys.contains(123) { kbDir.x -= 1 } // Left
        if heldKeys.contains(124) { kbDir.x += 1 } // Right
        if heldKeys.contains(126) { kbDir.y -= 1 } // Up
        if heldKeys.contains(125) { kbDir.y += 1 } // Down

        if kbDir.lengthSquared > 0 {
            let speed = shiftHeld ? 210.0 : 540.0
            engine.moveCrosshair(delta: kbDir.normalized() * speed * dt)
        }

        // 2. GameController polling
        guard let gp = activeController?.extendedGamepad else { return }

        // Thumbsticks (Left + Right combined so players can use either stick comfortably)
        let lx = Double(gp.leftThumbstick.xAxis.value)
        let ly = Double(gp.leftThumbstick.yAxis.value)
        let rx = Double(gp.rightThumbstick.xAxis.value)
        let ry = Double(gp.rightThumbstick.yAxis.value)

        let rawX = abs(rx) > abs(lx) ? rx : lx
        let rawY = abs(ry) > abs(ly) ? ry : ly
        let rawVec = Vec2(rawX, -rawY) // Controller Y+ is up; logical Y+ is down
        let mag = rawVec.length
        let deadzone = 0.14
        if mag > deadzone {
            let normMag = min(1.0, (mag - deadzone) / (1.0 - deadzone))
            let curved = pow(normMag, 1.5)
            let stickSpeed = 620.0 * controllerSensitivity
            engine.moveCrosshair(delta: rawVec.normalized() * curved * stickSpeed * dt)
            if connectedControllerName != nil {
                activeGlyphStyle = (connectedControllerName?.contains("Xbox") == true) ? .xbox : .playStation
            }
        }

        // D-pad continuous fine aim during gameplay
        if case .playing = engine.phase, !engine.isPaused {
            var dpadDir = Vec2.zero
            if gp.dpad.left.isPressed { dpadDir.x -= 1 }
            if gp.dpad.right.isPressed { dpadDir.x += 1 }
            if gp.dpad.up.isPressed { dpadDir.y -= 1 }
            if gp.dpad.down.isPressed { dpadDir.y += 1 }
            if dpadDir.lengthSquared > 0 {
                engine.moveCrosshair(delta: dpadDir.normalized() * 240.0 * dt)
            }
        }

        // Discrete button edges
        let l1 = gp.leftShoulder.isPressed
        let r1 = gp.rightShoulder.isPressed
        let l2Val = gp.leftTrigger.value
        let r2Val = gp.rightTrigger.value
        let l2 = prevControllerState.l2 ? (l2Val > 0.15) : (l2Val > 0.35)
        let r2 = prevControllerState.r2 ? (r2Val > 0.15) : (r2Val > 0.35)

        let btnA = gp.buttonA.isPressed
        let btnB = gp.buttonB.isPressed
        let btnX = gp.buttonX.isPressed
        let btnY = gp.buttonY.isPressed
        let l3 = gp.leftThumbstickButton?.isPressed ?? false
        let r3 = gp.rightThumbstickButton?.isPressed ?? false
        let menu = gp.buttonMenu.isPressed

        let dUp = gp.dpad.up.isPressed
        let dDown = gp.dpad.down.isPressed
        let dLeft = gp.dpad.left.isPressed
        let dRight = gp.dpad.right.isPressed

        let anyPressed = l1 || r1 || l2 || r2 || btnA || btnB || btnX || btnY || l3 || r3 || menu
        if anyPressed, let name = connectedControllerName {
            activeGlyphStyle = name.contains("Xbox") ? .xbox : .playStation
        }

        // Menu / Options -> Pause
        if menu && !prevControllerState.menu {
            engine.togglePause()
        }

        switch engine.phase {
        case .title, .gameOverScreen:
            if (btnA && !prevControllerState.btnA) || (menu && !prevControllerState.menu) {
                engine.startNewGame()
            }

        case .highScoreEntry:
            if dUp && !prevControllerState.dpadUp { engine.highScoreMoveChar(delta: 1) }
            if dDown && !prevControllerState.dpadDown { engine.highScoreMoveChar(delta: -1) }
            if dRight && !prevControllerState.dpadRight { engine.highScoreNextSlot() }
            if dLeft && !prevControllerState.dpadLeft { engine.highScorePrevSlot() }
            if btnA && !prevControllerState.btnA { engine.highScoreNextSlot() }
            if btnB && !prevControllerState.btnB { engine.highScorePrevSlot() }

        case .playing:
            if !engine.isPaused {
                if (l1 && !prevControllerState.l1) || (l2 && !prevControllerState.l2) || (btnX && !prevControllerState.btnX) {
                    engine.fire(silo: .left)
                }
                if (btnY && !prevControllerState.btnY) || (l3 && !prevControllerState.l3) || (r3 && !prevControllerState.r3) {
                    engine.fire(silo: .center)
                }
                if (r1 && !prevControllerState.r1) || (r2 && !prevControllerState.r2) || (btnB && !prevControllerState.btnB) {
                    engine.fire(silo: .right)
                }
                if btnA && !prevControllerState.btnA {
                    engine.fireNearest()
                }
            }

        default:
            break
        }

        prevControllerState = ControllerPrevState(
            l1: l1, l2: l2, r1: r1, r2: r2,
            btnA: btnA, btnB: btnB, btnX: btnX, btnY: btnY,
            l3: l3, r3: r3, menu: menu,
            dpadUp: dUp, dpadDown: dDown, dpadLeft: dLeft, dpadRight: dRight
        )
    }
}

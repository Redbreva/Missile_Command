import AppKit
import BBCController
import CoreHaptics
import GameController
import MissileCommandCore
import simd

enum InputDevice {
    case keyboard, mouse, playstation, xbox, gamepad
}

/// How the player plays besides the keyboard, chosen with F8: keyboard only (the default), or the mouse or a
/// joystick / game controller as well. The keyboard always works.
typealias ControlMode = BBCControlMode

enum FireCommand {
    case nearest
    case silo(SiloSlot)
}

struct MenuInput {
    var up = false, down = false, left = false, right = false
    var confirm = false, back = false, pause = false
}

/// Merges keyboard, mouse/trackpad crosshair, and game controllers into MissileCommandCore commands.
final class InputManager {
    private(set) var lastDevice: InputDevice = .keyboard
    private(set) var controllerName: String?
    var mouseFireMode: MouseFireMode = .smartNearest

    private var keys = Set<UInt16>()
    private var pressedThisFrame = Set<UInt16>()
    var typedCharacters: [Character] = []

    var mousePoint: CGPoint?
    private var mouseMovedSinceLast = false
    /// A left click on the picture since the last frame; only ever true with MOUSE chosen on F8. It starts a game.
    private(set) var mouseClicked = false
    private var pendingFires: [FireCommand] = []
    /// The mouse and the controller only count when the player has switched them on (F8).
    private(set) var mouseEnabled = false
    private(set) var controllerEnabled = false

    let controllerMonitor = BBCControllerMonitor()
    var hasController: Bool { controllerMonitor.hasController }
    var controllerBattery: BBCControllerBattery? { controllerMonitor.battery }
    private weak var controller: GCController?
    private var prevButtons: [String: Bool] = [:]
    private var haptics: CHHapticEngine?
    private var lastLight = SIMD3<Float>(-1, -1, -1)

    init() {
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.pickController()
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.pickController()
        }
        GCController.shouldMonitorBackgroundEvents = false
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        pickController()
    }

    private func pickController() {
        controllerMonitor.refreshController()
        let pick = controllerMonitor.controller
        if pick !== controller {
            controller = pick
            controllerName = pick?.vendorName
            setupHaptics()
            lastLight = SIMD3(-1, -1, -1)
            if let p = pick {
                lastDevice = Self.kind(of: p)
            }
        }
    }

    private static func kind(of c: GCController) -> InputDevice {
        if c.extendedGamepad is GCDualSenseGamepad || c.extendedGamepad is GCDualShockGamepad { return .playstation }
        if c.extendedGamepad is GCXboxGamepad { return .xbox }
        let name = (c.vendorName ?? "").lowercased()
        if name.contains("dualsense") || name.contains("dualshock") || name.contains("wireless controller") { return .playstation }
        if name.contains("xbox") { return .xbox }
        return .gamepad
    }

    // MARK: - View Events

    func keyDown(_ code: UInt16, characters: String?) {
        let firstPress = !keys.contains(code)
        if firstPress { pressedThisFrame.insert(code) }
        keys.insert(code)
        if let c = characters { typedCharacters.append(contentsOf: c) }
        if Self.aimKeys.contains(code) || Self.fireKeys.contains(code) {
            lastDevice = .keyboard
        }
        // Shots are queued for the next gameplay frame; anything queued off the play field is dropped at the end of the frame.
        guard firstPress else { return }
        switch code {
        case K.a, K.z, K.one:   pendingFires.append(.silo(.left))
        case K.s, K.x, K.two:   pendingFires.append(.silo(.center))
        case K.d, K.c, K.three: pendingFires.append(.silo(.right))
        case K.space, K.enter, K.keypadEnter: pendingFires.append(.nearest)
        default: break
        }
    }

    func keyUp(_ code: UInt16) { keys.remove(code) }

    func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        if flags.contains(.shift) { keys.insert(K.shift) } else { keys.remove(K.shift) }
    }

    func mouseMoved(to p: CGPoint, delta: CGFloat) {
        guard mouseEnabled else { return }
        mousePoint = p
        if delta > 1.0 {
            mouseMovedSinceLast = true
            lastDevice = .mouse
        }
    }

    func mouseButton(_ which: Int, down: Bool) {
        guard mouseEnabled, down else { return }
        lastDevice = .mouse
        if which == 0 { mouseClicked = true }
        switch (which, mouseFireMode) {
        case (0, .smartNearest):     pendingFires.append(.nearest)
        case (0, .threeButtonSilos): pendingFires.append(.silo(.left))
        case (1, .smartNearest):     pendingFires.append(.silo(.center))
        case (1, .threeButtonSilos): pendingFires.append(.silo(.right))
        default:                     pendingFires.append(.silo(.center))
        }
    }

    /// Switches the mouse and the controller on or off (F8); the keyboard always works.
    func setDevices(mouse: Bool, controller enable: Bool) {
        guard mouse != mouseEnabled || enable != controllerEnabled else { return }
        mouseEnabled = mouse
        controllerEnabled = enable
        clearAll()
        mousePoint = nil
        lastDevice = enable ? (controller.map(Self.kind(of:)) ?? .gamepad) : (mouse ? .mouse : .keyboard)
    }

    /// Space, Return, A or a click has just started the game, and must be let go before it does anything in it.
    func dropStartKeys() {
        for k in [K.space, K.enter, K.keypadEnter] {
            keys.remove(k)
            pressedThisFrame.remove(k)
        }
        pendingFires.removeAll()
        startHeld = true
    }

    private var startHeld = false
    private func padA(_ pad: GCExtendedGamepad) -> Bool {
        if !pad.buttonA.isPressed { startHeld = false }
        return pad.buttonA.isPressed && !startHeld
    }

    func clearAll() {
        keys.removeAll()
        pendingFires.removeAll()
        mouseMovedSinceLast = false
        mouseClicked = false
    }

    enum K {
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
        static let a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2, z: UInt16 = 6, x: UInt16 = 7, c: UInt16 = 8
        static let one: UInt16 = 18, two: UInt16 = 19, three: UInt16 = 20
        static let space: UInt16 = 49, enter: UInt16 = 36, keypadEnter: UInt16 = 76, esc: UInt16 = 53, p: UInt16 = 35
        static let m: UInt16 = 46, g: UInt16 = 5, f: UInt16 = 3, delete: UInt16 = 51
        static let shift: UInt16 = 900
    }

    static let aimKeys: Set<UInt16> = [K.left, K.right, K.up, K.down]
    static let fireKeys: Set<UInt16> = [K.a, K.s, K.d, K.z, K.x, K.c, K.one, K.two, K.three, K.space, K.enter, K.keypadEnter]

    func isDown(_ k: UInt16) -> Bool { keys.contains(k) }
    func wasPressed(_ k: UInt16) -> Bool { pressedThisFrame.contains(k) }

    func endFrame() {
        pressedThisFrame.removeAll()
        typedCharacters.removeAll()
        mouseMovedSinceLast = false
        mouseClicked = false
        pendingFires.removeAll(keepingCapacity: true)
    }

    // MARK: - Per-Frame Gameplay Sampling

    func sampleGameplay(engine: GameEngine, dt: Double, viewToLogical: (CGPoint) -> Vec2?) {
        // 1. Mouse aiming when pointer moved
        if mouseMovedSinceLast, let mp = mousePoint, let target = viewToLogical(mp) {
            engine.setCrosshair(logicalPos: target)
        }

        // 2. Keyboard arrow crosshair movement
        var aimX = 0.0, aimY = 0.0
        if isDown(K.left) { aimX -= 1 }
        if isDown(K.right) { aimX += 1 }
        if isDown(K.up) { aimY -= 1 }
        if isDown(K.down) { aimY += 1 }
        if aimX != 0 || aimY != 0 {
            let speed = isDown(K.shift) ? 210.0 : 520.0
            engine.moveCrosshair(delta: Vec2(aimX * speed * dt, aimY * speed * dt))
        }

        // 3. Fire commands buffered from keyboard/mouse events
        for cmd in pendingFires {
            switch cmd {
            case .nearest: engine.fireNearest()
            case let .silo(slot): engine.fire(silo: slot)
            }
        }
        pendingFires.removeAll(keepingCapacity: true)

        // 4. GameController aiming & firing
        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            func edge(_ key: String, _ now: Bool) -> Bool {
                let was = prevButtons[key] ?? false
                prevButtons[key] = now
                return now && !was
            }
            var used = false
            let lx = Double(pad.leftThumbstick.xAxis.value), ly = Double(pad.leftThumbstick.yAxis.value)
            let rx = Double(pad.rightThumbstick.xAxis.value), ry = Double(pad.rightThumbstick.yAxis.value)
            let sx = abs(rx) > abs(lx) ? rx : lx
            let sy = abs(ry) > abs(ly) ? ry : ly
            let mag = hypot(sx, sy)
            if mag > 0.16 {
                let norm = (mag - 0.16) / 0.84
                let speed = (160.0 + norm * norm * 620.0)
                engine.moveCrosshair(delta: Vec2((sx / mag) * speed * dt, -(sy / mag) * speed * dt))
                used = true
            }
            if pad.dpad.left.isPressed  { engine.moveCrosshair(delta: Vec2(-260 * dt, 0)); used = true }
            if pad.dpad.right.isPressed { engine.moveCrosshair(delta: Vec2(260 * dt, 0)); used = true }
            if pad.dpad.up.isPressed    { engine.moveCrosshair(delta: Vec2(0, -260 * dt)); used = true }
            if pad.dpad.down.isPressed  { engine.moveCrosshair(delta: Vec2(0, 260 * dt)); used = true }

            let l1 = edge("gp_l1", pad.leftShoulder.isPressed)
            let l2 = edge("gp_l2", pad.leftTrigger.value > 0.35)
            let bX = edge("gp_x", pad.buttonX.isPressed)
            let bY = edge("gp_y", pad.buttonY.isPressed)
            let r1 = edge("gp_r1", pad.rightShoulder.isPressed)
            let r2 = edge("gp_r2", pad.rightTrigger.value > 0.35)
            let bB = edge("gp_b", pad.buttonB.isPressed)
            let bA = edge("gp_a", padA(pad))

            if l1 || l2 || bX { engine.fire(silo: .left); used = true }
            if bY { engine.fire(silo: .center); used = true }
            if r1 || r2 || bB { engine.fire(silo: .right); used = true }
            if bA { engine.fireNearest(); used = true }

            if used { lastDevice = controller.map(Self.kind(of:)) ?? .gamepad }
        }
    }

    func consumeControllerPauseEdge() -> Bool {
        guard controllerEnabled, let pad = controllerMonitor.extendedGamepad else { return false }
        let now = pad.buttonMenu.isPressed
        let was = prevButtons["gp_menu"] ?? false
        prevButtons["gp_menu"] = now
        if now && !was {
            lastDevice = controller.map(Self.kind(of:)) ?? .gamepad
            return true
        }
        return false
    }

    func menu() -> MenuInput {
        var m = MenuInput()
        m.up = wasPressed(K.up)
        m.down = wasPressed(K.down)
        m.left = wasPressed(K.left)
        m.right = wasPressed(K.right)
        m.confirm = wasPressed(K.enter) || wasPressed(K.keypadEnter) || wasPressed(K.space)
        m.back = wasPressed(K.esc)
        m.pause = wasPressed(K.esc) || wasPressed(K.p)

        if controllerEnabled, let pad = controllerMonitor.extendedGamepad {
            func edge(_ key: String, _ now: Bool) -> Bool {
                let was = prevButtons[key] ?? false
                prevButtons[key] = now
                return now && !was
            }
            let ly = pad.leftThumbstick.yAxis.value, lx = pad.leftThumbstick.xAxis.value
            if edge("m_up", pad.dpad.up.isPressed || ly > 0.6) { m.up = true }
            if edge("m_down", pad.dpad.down.isPressed || ly < -0.6) { m.down = true }
            if edge("m_left", pad.dpad.left.isPressed || lx < -0.6) { m.left = true }
            if edge("m_right", pad.dpad.right.isPressed || lx > 0.6) { m.right = true }
            if edge("m_a", pad.buttonA.isPressed) { m.confirm = true; lastDevice = controller.map(Self.kind(of:)) ?? .gamepad }
            if edge("m_b", pad.buttonB.isPressed) { m.back = true }
            if edge("m_menu", pad.buttonMenu.isPressed) { m.pause = true; lastDevice = controller.map(Self.kind(of:)) ?? .gamepad }
        }
        return m
    }

    // MARK: - CoreHaptics & DualSense Lightbar

    private func setupHaptics() {
        haptics?.stop()
        haptics = nil
        guard let c = controller, let h = c.haptics?.createEngine(withLocality: .default) else { return }
        h.isAutoShutdownEnabled = true
        h.resetHandler = { [weak h] in try? h?.start() }
        do {
            try h.start()
            haptics = h
        } catch {
            haptics = nil
        }
    }

    func rumble(intensity: Float, sharpness: Float, duration: Double = 0) {
        guard controllerEnabled, let h = haptics else { return }
        try? h.start()
        let type: CHHapticEvent.EventType = duration > 0 ? .hapticContinuous : .hapticTransient
        let e = CHHapticEvent(eventType: type, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
        ], relativeTime: 0, duration: duration)
        if let p = try? CHHapticPattern(events: [e], parameters: []), let player = try? h.makePlayer(with: p) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
    }

    func updateLightBar(palette: ArcadePalette, cityHitFlash: Double, active: Bool) {
        guard let light = controllerMonitor.controller?.light else { return }
        let target: SIMD3<Float>
        if !active {
            target = SIMD3(0.2, 0.5, 0.95)
        } else if cityHitFlash > 0.1 {
            target = SIMD3(1.0, 0.08, 0.08)
        } else {
            target = SIMD3(palette.lightBarRGB.0, palette.lightBarRGB.1, palette.lightBarRGB.2)
        }
        if simd_distance(target, lastLight) > 0.04 {
            lastLight = target
            light.color = GCColor(red: target.x, green: target.y, blue: target.z)
        }
    }
}

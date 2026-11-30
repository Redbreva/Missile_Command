import AppKit
import Metal
import MetalKit
import MissileCommandCore

@MainActor
public protocol GameMTKViewDelegate: AnyObject {
    func gameView(_ view: GameMTKView, keyDown event: NSEvent)
    func gameView(_ view: GameMTKView, keyUp event: NSEvent)
    func gameView(_ view: GameMTKView, flagsChanged event: NSEvent)
    func gameView(_ view: GameMTKView, mouseMovedTo point: NSPoint)
    func gameView(_ view: GameMTKView, mouseClicked button: Int, at point: NSPoint)
    func gameViewDidLoseFocus(_ view: GameMTKView)
}

@MainActor
public final class GameMTKView: MTKView {
    public weak var inputDelegate: GameMTKViewDelegate?
    private var trackingArea: NSTrackingArea?
    private var isCursorHidden = false

    public override var acceptsFirstResponder: Bool { true }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    public func setSystemCursorVisible(_ visible: Bool) {
        if visible && isCursorHidden {
            NSCursor.unhide()
            isCursorHidden = false
        } else if !visible && !isCursorHidden {
            NSCursor.hide()
            isCursorHidden = true
        }
    }

    public override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            setSystemCursorVisible(true)
        }
    }

    public override func resignFirstResponder() -> Bool {
        setSystemCursorVisible(true)
        inputDelegate?.gameViewDidLoseFocus(self)
        return super.resignFirstResponder()
    }

    public override func mouseExited(with event: NSEvent) {
        setSystemCursorVisible(true)
        super.mouseExited(with: event)
    }

    public override func keyDown(with event: NSEvent) {
        inputDelegate?.gameView(self, keyDown: event)
    }

    public override func keyUp(with event: NSEvent) {
        inputDelegate?.gameView(self, keyUp: event)
    }

    public override func flagsChanged(with event: NSEvent) {
        inputDelegate?.gameView(self, flagsChanged: event)
    }

    public override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func rightMouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseMovedTo: pt)
    }

    public override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseClicked: 0, at: pt)
    }

    public override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseClicked: 1, at: pt)
    }

    public override func otherMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        inputDelegate?.gameView(self, mouseClicked: 2, at: pt)
    }
}

@MainActor
public final class GameViewController: NSViewController, MTKViewDelegate, GameMTKViewDelegate, InputManagerDelegate {
    private enum PrefKeys {
        static let displayMode = "MissileCommand.displayMode"
        static let mouseFireMode = "MissileCommand.mouseFireMode"
        static let isMuted = "MissileCommand.isMuted"
        static let volume = "MissileCommand.volume"
    }

    public let engine = GameEngine()
    public let audioEngine = AudioEngine()
    public let inputManager = InputManager()

    private var metalView: GameMTKView!
    private var renderer: MetalRenderer?
    private var lastTimestamp: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
    private var accumulator: Double = 0
    private let fixedDt: Double = 1.0 / 120.0

    public var displayMode: DisplayMode = .phosphorHD {
        didSet {
            renderer?.displayMode = displayMode
            UserDefaults.standard.set(displayMode.rawValue, forKey: PrefKeys.displayMode)
        }
    }

    public var mouseFireMode: MouseFireMode = .smartNearest {
        didSet {
            inputManager.mouseFireMode = mouseFireMode
            UserDefaults.standard.set(mouseFireMode.rawValue, forKey: PrefKeys.mouseFireMode)
        }
    }

    public var isMuted: Bool = false {
        didSet {
            audioEngine.isMuted = isMuted
            renderer?.isMuted = isMuted
            UserDefaults.standard.set(isMuted, forKey: PrefKeys.isMuted)
        }
    }

    public var volume: Float = 0.8 {
        didSet {
            let clamped = min(1.0, max(0.0, volume))
            if clamped != volume {
                volume = clamped
                return
            }
            audioEngine.volume = volume
            UserDefaults.standard.set(volume, forKey: PrefKeys.volume)
        }
    }

    public override func loadView() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            let fallback = NSView(frame: NSRect(x: 0, y: 0, width: 1024, height: 768))
            self.view = fallback
            return
        }

        let mtk = GameMTKView(frame: NSRect(x: 0, y: 0, width: 1024, height: 768), device: device)
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.clearColor = MTLClearColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 1.0)
        mtk.preferredFramesPerSecond = 120
        mtk.enableSetNeedsDisplay = false
        mtk.isPaused = false
        mtk.autoresizingMask = [.width, .height]
        mtk.delegate = self
        mtk.inputDelegate = self

        self.metalView = mtk
        self.view = mtk
        self.renderer = MetalRenderer(device: device, colorPixelFormat: mtk.colorPixelFormat)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        inputManager.delegate = self
        loadPreferences()
    }

    public override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(metalView)
        audioEngine.ensureStarted()
    }

    public func cleanupBeforeTerminate() {
        metalView?.setSystemCursorVisible(true)
        audioEngine.silenceAmbient()
    }

    public func handleWindowResignKey() {
        metalView?.setSystemCursorVisible(true)
        inputManager.clearHeldKeys()
        if case .playing = engine.phase, !engine.isPaused {
            engine.togglePause()
        }
    }

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if let rawMode = defaults.object(forKey: PrefKeys.displayMode) as? Int,
           let mode = DisplayMode(rawValue: rawMode) {
            displayMode = mode
        } else {
            displayMode = .phosphorHD
        }

        if let rawMouse = defaults.object(forKey: PrefKeys.mouseFireMode) as? Int,
           let fireMode = MouseFireMode(rawValue: rawMouse) {
            mouseFireMode = fireMode
        } else {
            mouseFireMode = .smartNearest
        }

        isMuted = defaults.bool(forKey: PrefKeys.isMuted)
        if let savedVol = defaults.object(forKey: PrefKeys.volume) as? Float {
            volume = savedVol
        } else {
            volume = 0.8
        }
    }

    // MARK: - Actions for Menu Bar & Shortcuts

    public func startNewGame() {
        audioEngine.ensureStarted()
        engine.startNewGame()
    }

    public func togglePause() {
        engine.togglePause()
    }

    public func returnToTitle() {
        engine.returnToTitle()
    }

    public func cycleDisplayMode() {
        displayMode = displayMode.next()
    }

    public func toggleMute() {
        isMuted.toggle()
    }

    public func adjustVolume(delta: Float) {
        volume = min(1.0, max(0.0, volume + delta))
        if volume > 0 && isMuted {
            isMuted = false
        }
    }

    // MARK: - MTKViewDelegate

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        let now = CFAbsoluteTimeGetCurrent()
        var frameDt = now - lastTimestamp
        lastTimestamp = now
        if frameDt < 0 || frameDt > 0.05 {
            frameDt = fixedDt
        }

        accumulator += frameDt
        while accumulator >= fixedDt {
            inputManager.pollContinuous(dt: fixedDt, engine: engine)
            engine.update(dt: fixedDt)
            accumulator -= fixedDt
        }

        // Sync audio & haptics
        let soundEvents = engine.drainSoundEvents()
        let hapticEvents = engine.drainHapticEvents()
        if engine.isPaused {
            audioEngine.silenceAmbient()
        } else {
            audioEngine.process(
                events: soundEvents,
                flyerActive: engine.hasActiveFlyer,
                flyerPan: engine.flyerPan,
                smartBombActive: engine.hasActiveSmartBomb,
                smartBombPan: engine.smartBombPan
            )
        }
        inputManager.playHaptics(hapticEvents)
        inputManager.updateDualSenseLightBar(palette: engine.currentPalette, cityHitFlash: engine.cityHitFlash)

        // Update cursor visibility cleanly
        let hideCursor: Bool
        switch engine.phase {
        case .playing, .waveIntro, .fastForwardDoom:
            hideCursor = !engine.isPaused && (view.window?.isKeyWindow ?? false)
        default:
            hideCursor = false
        }
        metalView.setSystemCursorVisible(!hideCursor)

        // Render frame
        renderer?.activeGlyphStyle = inputManager.activeGlyphStyle
        renderer?.connectedControllerName = inputManager.connectedControllerName
        renderer?.render(engine: engine, in: view)
    }

    // MARK: - GameMTKViewDelegate

    public func gameView(_ view: GameMTKView, keyDown event: NSEvent) {
        audioEngine.ensureStarted()
        inputManager.handleKeyDown(event, engine: engine)
    }

    public func gameView(_ view: GameMTKView, keyUp event: NSEvent) {
        inputManager.handleKeyUp(event)
    }

    public func gameView(_ view: GameMTKView, flagsChanged event: NSEvent) {
        inputManager.handleFlagsChanged(event)
    }

    public func gameView(_ view: GameMTKView, mouseMovedTo point: NSPoint) {
        let pf = MetalRenderer.playfieldRect(in: view.bounds)
        inputManager.handleMouseMoved(viewPoint: point, playfieldRect: pf, engine: engine)
    }

    public func gameView(_ view: GameMTKView, mouseClicked button: Int, at point: NSPoint) {
        audioEngine.ensureStarted()
        let pf = MetalRenderer.playfieldRect(in: view.bounds)
        inputManager.handleMouseClick(button: button, viewPoint: point, playfieldRect: pf, engine: engine)
    }

    public func gameViewDidLoseFocus(_ view: GameMTKView) {
        inputManager.clearHeldKeys()
    }

    // MARK: - InputManagerDelegate

    public func inputManagerDidRequestCycleDisplayMode() {
        cycleDisplayMode()
    }

    public func inputManagerDidRequestToggleMute() {
        toggleMute()
    }

    public func inputManagerDidRequestToggleFullscreen() {
        view.window?.toggleFullScreen(nil)
    }
}

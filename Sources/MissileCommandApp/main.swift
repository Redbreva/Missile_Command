import AppKit
import MetalKit
import MissileCommandCore

/// Metal view forwarding keyboard, mouse, and trackpad events to InputManager.
final class GameView: MTKView {
    weak var inputManager: InputManager?
    var isPlayingProvider: (() -> Bool)?
    var hideCursor = false {
        didSet {
            if hideCursor != oldValue { window?.invalidateCursorRects(for: self) }
        }
    }
    private let blankCursor: NSCursor = {
        let img = NSImage(size: NSSize(width: 1, height: 1))
        return NSCursor(image: img, hotSpot: .zero)
    }()

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: hideCursor ? blankCursor : .arrow)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited,
                                                               .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    override func cursorUpdate(with event: NSEvent) {
        if hideCursor { blankCursor.set() } else { NSCursor.arrow.set() }
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        inputManager?.keyDown(event.keyCode,
                              characters: event.isARepeat ? nil : event.charactersIgnoringModifiers,
                              isPlaying: isPlayingProvider?() ?? false)
    }

    override func keyUp(with event: NSEvent) { inputManager?.keyUp(event.keyCode) }
    override func flagsChanged(with event: NSEvent) { inputManager?.flagsChanged(event.modifierFlags) }

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    override func mouseMoved(with event: NSEvent) {
        inputManager?.mouseMoved(to: point(event), delta: hypot(event.deltaX, event.deltaY))
    }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    override func rightMouseDragged(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let which = event.modifierFlags.contains(.control) ? 1 : 0
        inputManager?.mouseMoved(to: point(event), delta: 10)
        inputManager?.mouseButton(which, down: true, isPlaying: isPlayingProvider?() ?? false)
    }
    override func mouseUp(with event: NSEvent) {
        inputManager?.mouseButton(0, down: false, isPlaying: false)
        inputManager?.mouseButton(1, down: false, isPlaying: false)
    }
    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        inputManager?.mouseMoved(to: point(event), delta: 10)
        inputManager?.mouseButton(1, down: true, isPlaying: isPlayingProvider?() ?? false)
    }
    override func otherMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        inputManager?.mouseMoved(to: point(event), delta: 10)
        inputManager?.mouseButton(2, down: true, isPlaying: isPlayingProvider?() ?? false)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, MTKViewDelegate, GameSceneHost, NSWindowDelegate {
    var window: NSWindow!
    var view: GameView!
    var renderer: Renderer!
    var scene: GameScene!
    let input = InputManager()
    let audio = AudioEngine()
    let frame = FrameData()
    var lastTime = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = Renderer(device: device) else {
            let alert = NSAlert()
            alert.messageText = "Missile Command requires a Metal graphics device."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        renderer = r
        buildMenu()

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = min(1440, screen.width * 0.9), h = min(900, screen.height * 0.9)
        let rect = NSRect(x: screen.midX - w / 2, y: screen.midY - h / 2, width: w, height: h)
        window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
                          defer: false)
        window.title = "MISSILE COMMAND"
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentMinSize = NSSize(width: 960, height: 640)
        window.backgroundColor = .black
        window.delegate = self
        window.acceptsMouseMovedEvents = true

        view = GameView(frame: NSRect(origin: .zero, size: rect.size), device: device)
        view.colorPixelFormat = r.outputFormat
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.delegate = self
        view.inputManager = input
        view.isPlayingProvider = { [weak self] in
            guard let self else { return false }
            if case .playing = self.scene.engine.phase, !self.scene.engine.isPaused { return true }
            return false
        }
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        scene = GameScene(renderer: r, audio: audio, input: input)
        scene.host = self
        audio.start()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidResignActive(_ notification: Notification) {
        scene?.pauseIfPlaying()
        input.clearAll()
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Missile Command", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Missile Command", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Missile Command", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let gameItem = NSMenuItem()
        main.addItem(gameItem)
        let gameMenu = NSMenu(title: "Game")
        gameMenu.addItem(withTitle: "Toggle Mouse Fire Mode", action: #selector(toggleMouseMode), keyEquivalent: "")
        gameItem.submenu = gameMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Next Display Mode", action: #selector(nextDisplayMode), keyEquivalent: "g")
        let fs = viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(toggleFullScreenMenu), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(withTitle: "Mute Sound", action: #selector(toggleMuteMenu), keyEquivalent: "m")
        viewItem.submenu = viewMenu
        NSApp.mainMenu = main
    }

    @objc func toggleMouseMode() { scene?.toggleMouseFireMode() }
    @objc func nextDisplayMode() { scene?.cycleDisplayMode() }
    @objc func toggleFullScreenMenu() { toggleFullscreen() }
    @objc func toggleMuteMenu() { scene?.toggleMute() }

    func toggleFullscreen() { window?.toggleFullScreen(nil) }
    func quitApp() { NSApp.terminate(nil) }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in mtkView: MTKView) {
        let now = CACurrentMediaTime()
        let dt = now - lastTime
        lastTime = now
        scene.update(dt: dt, viewPoints: mtkView.bounds.size, pixelHeight: mtkView.drawableSize.height)
        view.hideCursor = scene.engine.phase == .playing && !scene.engine.isPaused
        scene.buildFrame(frame)
        guard let drawable = mtkView.currentDrawable, let cb = renderer.queue.makeCommandBuffer() else { return }
        renderer.render(frame, to: drawable.texture, commandBuffer: cb)
        cb.present(drawable)
        cb.commit()
    }
}

// MARK: - Entry Point

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    IconRenderer.write(to: args[i + 1])
    exit(0)
}
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    Snapshot.run(outputDirectory: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()

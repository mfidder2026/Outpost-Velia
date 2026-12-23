import AppKit
import SwiftUI
import SceneKit

/// One 3D view with the interface on top, driven by the display's own clock.
final class Stage: NSView {
    let game: Game
    private let view = SCNView()
    private let hud: NSHostingView<HUD>
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var shown: SCNScene?
    /// Measured frames per second, for `--smoke`.
    var frames = 0
    var slowest: CFTimeInterval = 0

    init(game: Game) {
        self.game = game
        hud = NSHostingView(rootView: HUD(game: game))
        super.init(frame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = true
        view.backgroundColor = .black
        for v in [view, hud] as [NSView] { v.frame = bounds; v.autoresizingMask = [.width, .height]; addSubview(v) }
        swap()
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate(); link = nil
        guard window != nil else { return }
        link = displayLink(target: self, selector: #selector(tick(_:)))
        link!.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let gap = last == 0 ? 1 / 60 : now - last
        last = now
        frames += 1
        if frames > 30 { slowest = max(slowest, gap) }
        // After a hiccup (or a sleeping Mac) never jump more than a beat.
        game.step(Float(min(gap, 1 / 15)))
        swap()
    }

    private func swap() {
        guard shown !== game.scene else { return }
        shown = game.scene
        view.scene = game.scene
        view.pointOfView = game.camera
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private(set) var stage: Stage!
    private var monitor: Any?
    var onReady: ((Stage) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu()
        Jukebox.shared.start()
        let game = Game()
        stage = Stage(game: game)
        window = NSWindow(contentRect: stage.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Outpost Velia"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = stage
        window.contentAspectRatio = NSSize(width: 16, height: 10)
        window.minSize = NSSize(width: 960, height: 600)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        if let screen = NSScreen.main?.visibleFrame {
            let w = min(1440, screen.width * 0.94, screen.height * 0.94 * 1.6)
            window.setContentSize(NSSize(width: w, height: w / 1.6))
        }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            if event.modifierFlags.contains(.command) { return event }
            if event.type == .keyUp { game.key(up: event.keyCode) } else if !event.isARepeat { game.key(down: event.keyCode, characters: event.characters ?? "") }
            return nil
        }
        onReady?(stage)
    }

    /// Letting go of the window also lets go of every key, and stops the clock.
    func windowDidResignKey(_ notification: Notification) {
        guard let game = stage?.game else { return }
        game.releaseKeys()
        if game.screen == .play && game.overlay == nil { game.escape() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func menu() {
        let bar = NSMenu(), app = NSMenuItem(), view = NSMenuItem()
        app.submenu = NSMenu(); view.submenu = NSMenu(title: "View")
        app.submenu!.addItem(withTitle: "Hide Outpost Velia", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.submenu!.addItem(withTitle: "Quit Outpost Velia", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let full = view.submenu!.addItem(withTitle: "Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        full.keyEquivalentModifierMask = [.command, .control]
        bar.addItem(app); bar.addItem(view)
        NSApp.mainMenu = bar
    }
}

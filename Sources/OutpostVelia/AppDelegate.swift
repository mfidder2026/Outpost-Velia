import AppKit
import SwiftUI

/// Hosts the SwiftUI game in a native macOS window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var viewModel: GameViewModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let viewModel = GameViewModel()
        self.viewModel = viewModel

        let hosting = NSHostingView(rootView: GameView(viewModel: viewModel))
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OUTPOST: The Founding of Velia"
        window.contentView = hosting
        window.minSize = NSSize(width: 900, height: 620)
        window.center()
        window.makeKeyAndOrderFront(nil)

        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
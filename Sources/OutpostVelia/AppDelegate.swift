import AppKit
import SceneKit

/// Placeholder until the SwiftUI game screens land (M2+).
/// For now the app shows the M0 diorama of Velia.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let scnView = SCNView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        scnView.scene = VeliaScene.makeScene()
        scnView.allowsCameraControl = true
        scnView.backgroundColor = .black
        scnView.antialiasingMode = .multisampling4X

        window = NSWindow(
            contentRect: scnView.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "OUTPOST: The Founding of Velia"
        window.contentView = scnView
        window.center()
        window.makeKeyAndOrderFront(nil)

        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
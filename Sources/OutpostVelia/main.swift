import AppKit
import SceneKit

// OUTPOST: The Founding of Velia — milestone M0.
//
// Boots a native macOS window with the SceneKit diorama of Velia:
// 44 land plots around the town of Haven, plus an orbit camera.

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

        // `--smoke` renders for a moment and exits cleanly (CI-style check).
        if CommandLine.arguments.contains("--smoke") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("smoke test OK")
                exit(EXIT_SUCCESS)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
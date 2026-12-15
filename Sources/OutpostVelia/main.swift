import AppKit
import SceneKit
import GameCore

// OUTPOST: The Founding of Velia
//
// Command line:
//   OutpostVelia                 -> start the game window
//   OutpostVelia --smoke         -> render the diorama for a moment and exit
//   OutpostVelia --simulate [N]  -> run N headless AI games (balance checks)

let arguments = CommandLine.arguments

if arguments.contains("--simulate") {
    let count: Int
    if let index = arguments.firstIndex(of: "--simulate"), arguments.count > index + 1,
       let parsed = Int(arguments[index + 1]) {
        count = parsed
    } else {
        count = 10
    }
    let seed: UInt64?
    if let index = arguments.firstIndex(of: "--seed"), arguments.count > index + 1 {
        seed = UInt64(arguments[index + 1])
    } else {
        seed = nil
    }
    let showLog = arguments.contains("--log")
    let modes: [GameMode] = [.beginner, .standard, .tournament]
    var collapsed = 0
    for game in 1...max(1, count) {
        let mode = modes[(game - 1) % modes.count]
        let state = GameSimulator.run(seed: seed.map { $0 + UInt64(game) }, mode: mode)
        let scores = state.players.map { "\($0.name):$\($0.money)/score\($0.score)" }.joined(separator: "  ")
        let colony = state.players.reduce(0) { $0 + $1.score }
        if state.ending?.collapsed == true { collapsed += 1 }
        print("game \(game) [\(mode.rawValue)] rounds=\(state.round)/\(state.totalRounds) phase=\(state.phase.rawValue) colony=\(colony) ending=\(state.ending?.title ?? "-")")
        print("  \(scores)")
        if showLog {
            for line in state.log { print("  | \(line)") }
        }
    }
    if count > 1 {
        print("collapses: \(collapsed)/\(count)")
    }
    exit(EXIT_SUCCESS)
}

if arguments.contains("--smoke") {
    // Render the Velia diorama briefly, then exit cleanly.
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)

    final class SmokeDelegate: NSObject, NSApplicationDelegate {
        var window: NSWindow!
        func applicationDidFinishLaunching(_ notification: Notification) {
            let demo = GameState(mode: .standard, humanRaces: [.bumpkin],
                                 aiDifficulty: .normal, seed: 42)
            let scnView = SCNView(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
            scnView.scene = MapView3D.makeScene(from: demo)
            window = NSWindow(contentRect: scnView.frame,
                              styleMask: [.titled, .closable],
                              backing: .buffered, defer: false)
            window.title = "Velia smoke test"
            window.contentView = scnView
            window.makeKeyAndOrderFront(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("smoke test OK")
                exit(EXIT_SUCCESS)
            }
        }
    }
    let delegate = SmokeDelegate()
    app.delegate = delegate
    app.run()
    exit(EXIT_SUCCESS)
}

// MARK: - Game window

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
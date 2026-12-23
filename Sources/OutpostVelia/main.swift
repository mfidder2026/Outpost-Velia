import AppKit
import SceneKit
import GameCore

// Outpost Velia
//
//   OutpostVelia                                  play
//   OutpostVelia --simulate [N] [--seed S] [--log]  N games between computers
//   OutpostVelia --mute                           play without sound
//   OutpostVelia --smoke                          open the window, measure, quit
//   OutpostVelia --show EVENT                    open the window on a harvest with that event
//   OutpostVelia --rehearse DIR [players] [mode]  a robot plays a whole game; pictures go to DIR
//                [--seed S] [--fps 120] [--blind]    ... at another frame rate, or without pictures
//   OutpostVelia --disasters DIR [mode] [event]   every disaster, photographed as it unfolds
//   OutpostVelia --films DIR [film]               the films between the rounds
//   OutpostVelia --shots DIR [sheet]              renders of the models and scenes

let arguments = CommandLine.arguments
func value(after flag: String, _ offset: Int = 1) -> String? {
    guard let i = arguments.firstIndex(of: flag), arguments.count > i + offset, !arguments[i + offset].hasPrefix("--") else { return nil }
    return arguments[i + offset]
}

if arguments.contains("--simulate") {
    let count = max(1, value(after: "--simulate").flatMap(Int.init) ?? 10)
    let seed = value(after: "--seed").flatMap(UInt64.init)
    let modes: [GameMode] = [.beginner, .standard, .tournament]
    var collapsed = 0
    for game in 1...count {
        let mode = modes[(game - 1) % modes.count]
        let state = GameSimulator.run(seed: seed.map { $0 + UInt64(game) }, mode: mode)
        if state.ending?.collapsed == true { collapsed += 1 }
        print("game \(game) [\(mode.rawValue)] rounds=\(state.round)/\(state.totalRounds) colony=\(state.players.reduce(0) { $0 + $1.score }) ending=\(state.ending?.title ?? "-")")
        print("  " + state.players.map { "\($0.name):$\($0.money)/score\($0.score)" }.joined(separator: "  "))
        if arguments.contains("--log") { for line in state.log { print("  | \(line)") } }
    }
    if count > 1 { print("collapses: \(collapsed)/\(count)") }
    exit(EXIT_SUCCESS)
}

if let directory = value(after: "--shots") {
    Darkroom.run(directory: directory, only: value(after: "--shots", 2))
    exit(EXIT_SUCCESS)
}

if let directory = value(after: "--disasters") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let robot = Rehearsal(Game(seed: 1), humans: 0, directory: directory)
        robot.disasters(mode: value(after: "--disasters", 2).flatMap(GameMode.init(rawValue:)) ?? .standard, only: value(after: "--disasters", 3))
        print(robot.trouble.isEmpty ? "no trouble" : robot.trouble.joined(separator: ", "))
    }
    exit(EXIT_SUCCESS)
}

if let directory = value(after: "--films") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        Rehearsal(Game(seed: 1), humans: 0, directory: directory).films(only: value(after: "--films", 2))
    }
    exit(EXIT_SUCCESS)
}

if let directory = value(after: "--rehearse") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        if arguments.contains("--continue") {
            // Plays on from a saved game, and saves: only ever from a copy, in a home of its own.
            guard ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] != nil else { print("--continue needs CFFIXED_USER_HOME with a copy of the saved game"); exit(EXIT_FAILURE) }
            let robot = Rehearsal(Game(), humans: 1, directory: directory)
            robot.resuming()
            robot.report()
            exit(EXIT_SUCCESS)
        }
        let people = min(4, max(1, value(after: "--rehearse", 2).flatMap(Int.init) ?? 1))
        let mode = value(after: "--rehearse", 3).flatMap(GameMode.init(rawValue:)) ?? .beginner
        let seed = value(after: "--seed").flatMap(UInt64.init) ?? 42
        let game = Game(seed: seed)
        game.savesGames = false
        let robot = Rehearsal(game, humans: people, directory: directory)
        robot.photos = !arguments.contains("--blind")
        if let fps = value(after: "--fps").flatMap(Float.init) { robot.frame = 1 / fps }
        if people == 1 && mode == .beginner && robot.photos { robot.opening() }
        else { game.rehearse(mode: mode, races: Array([Race.octari, .tincan, .petalin, .hummock].prefix(people)), seed: seed) }
        game.savesGames = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] != nil // only in a home of its own
        let begin = Date()
        let finished = robot.play()
        robot.farewell()
        robot.run(2); robot.photo("11-finale")
        if game.state?.ending?.collapsed != true { robot.signScores() }
        if let s = game.state {
            print("\(finished ? "finished" : "STOPPED") after \(s.round) rounds in \(Int(Date().timeIntervalSince(begin)))s; colony \(s.players.reduce(0) { $0 + $1.score }); \(s.ending?.title ?? "no ending")")
            for p in s.players { print("  \(p.name) \(p.isAI ? "" : "(robot) ")$\(p.money) score \(p.score)") }
        }
        robot.report()
        print("\(Int(robot.time / 60)) minutes of play, \(robot.surveys) surveys of free land"); print("walked into things for \(String(format: "%.1f", robot.stuckTotal)) s; \(robot.trouble.isEmpty ? "no trouble" : robot.trouble.joined(separator: ", "))")
    }
    exit(EXIT_SUCCESS)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    if arguments.contains("--mute") { Jukebox.shared.muted = true }
    if arguments.contains("--smoke") {
        Jukebox.shared.muted = true
        delegate.onReady = { stage in
            // Press Space twice through the real event queue: title, setup, cast.
            func press(_ code: UInt16, at time: Double) {
                for (kind, delay) in [(NSEvent.EventType.keyDown, 0.0), (.keyUp, 0.1)] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + time + delay) {
                        NSApp.postEvent(NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: stage.window!.windowNumber,
                                                         context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: code)!, atStart: false)
                    }
                }
            }
            print("window \(stage.window!.windowNumber)"); fflush(stdout)
            press(49, at: 2); press(49, at: 3.5)
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                print(String(format: "smoke test %@: %d frames in 6 s, slowest %.0f ms, screen %@, music level %.3f", stage.game.screen == .cast ? "OK" : "FAILED", stage.frames, stage.slowest * 1000, "\(stage.game.screen)", Jukebox.shared.heard))
                exit(stage.game.screen == .cast ? EXIT_SUCCESS : EXIT_FAILURE)
            }
        }
    }
    if arguments.contains("--show") {
        let names = GlobalEvent.allCases.map(\.rawValue)
        guard let event = value(after: "--show").flatMap(GlobalEvent.init(rawValue:)), let (before, after) = Rehearsal.harvest(with: event, mode: .standard) else {
            print("--show needs one of: \(names.joined(separator: ", "))"); exit(EXIT_FAILURE)
        }
        delegate.onReady = { stage in
            stage.game.rehearse(harvest: after, before: before)
            stage.frames = 0; stage.slowest = 0
            let start = Date()
            Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { timer in
                MainActor.assumeIsolated {
                    guard stage.game.harvestStage == .summary else { return }
                    let t = Date().timeIntervalSince(start)
                    print(String(format: "%@: %.0f frames a second over %.1f s, slowest %.0f ms", event.rawValue, Double(stage.frames) / t, t, stage.slowest * 1000)); fflush(stdout)
                    timer.invalidate()
                }
            }
        }
    }
    app.delegate = delegate
    app.run()
}

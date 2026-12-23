import AppKit
import LyricsCore
import LyricsLibrary

/// Stands in for Spotify. It plays by the real clock, and the test moves it about.
final class FakeSpotify: MusicPlayer {
    private struct State {
        var track = "spotify:track:a"
        var isPlaying = true
        var position = 0.0
        var since = ProcessInfo.processInfo.systemUptime
        var answersIn = 0.0
        var questions = 0

        func position(at time: Double) -> Double { isPlaying ? position + time - since : position }
    }

    private nonisolated let state = Locked(State())

    nonisolated var position: Double { state.with { $0.position(at: ProcessInfo.processInfo.systemUptime) } }
    nonisolated var questions: Int { state.with(\.questions) }

    nonisolated func play(_ track: String = "spotify:track:a", from position: Double) {
        state.with { ($0.track, $0.position, $0.isPlaying, $0.since) = (track, position, true, ProcessInfo.processInfo.systemUptime) }
    }

    nonisolated func pause() {
        state.with { ($0.position, $0.isPlaying) = ($0.position(at: ProcessInfo.processInfo.systemUptime), false) }
    }

    nonisolated func answer(in seconds: Double) { state.with { $0.answersIn = seconds } }

    nonisolated func askPermission(_ process: pid_t) async -> Int { 0 }

    nonisolated func reading(from process: pid_t) async throws(SpotifyFailure) -> PlaybackReading {
        let asked = ProcessInfo.processInfo.systemUptime
        let wait = state.with { $0.questions += 1; return $0.answersIn }
        if wait > 0 { try? await Task.sleep(for: .seconds(wait), tolerance: .zero) }
        let answered = ProcessInfo.processInfo.systemUptime
        return state.with {
            PlaybackReading(trackID: $0.track, state: $0.isPlaying ? .playing : .paused, position: $0.position(at: (asked + answered) / 2),
                            askedAt: asked, answeredAt: answered)
        }
    }

    nonisolated func track(from process: pid_t) async throws(SpotifyFailure) -> Track? {
        Track(id: state.with(\.track), title: "Quiet Lamp", artist: "Lamp", album: "Boats", durationMS: 200_000)
    }
}

nonisolated final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func with<Result>(_ work: (inout Value) -> Result) -> Result { lock.withLock { work(&value) } }
}

/// The app's engine with everything around it replaced. Nothing is drawn on the screen.
final class Stage {
    static let layout = IslandLayout(notch: CGSize(width: 220, height: 38), centre: 900, screenTop: 1169, textSize: 14)

    let spotify = FakeSpotify()
    let centers = SystemWatcher.Centers(workspace: NotificationCenter(), everywhere: NotificationCenter(), app: NotificationCenter())
    let engine: Engine
    /// Nil while there is no screen with a notch.
    var layout: IslandLayout? {
        get { notch.with(\.self) }
        set { notch.with { $0 = newValue } }
    }

    /// What the user has asked for under Accessibility.
    var options: DisplayOptions {
        get { asked.with(\.self) }
        set { asked.with { $0 = newValue } }
    }

    private let asked: Locked<DisplayOptions>
    private let notch: Locked<IslandLayout?>
    let folder = URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)")

    /// `withWords` is for lyrics with a time for every word.
    init(withWords: Bool = false, isLocked: @escaping @MainActor () -> Bool = { false }) {
        let notch = Locked<IslandLayout?>(Self.layout), asked = Locked(DisplayOptions()), spotify = spotify
        self.notch = notch
        self.asked = asked
        let web = LRCLIB(pause: .milliseconds(1)) { request in
            (request.url!.path().hasSuffix("search") ? Data("[]".utf8) : withWords ? Self.recordWithWords : Self.record,
             HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        engine = Engine(log: EventLog(folder: folder.appending(path: "logs"), writesByItself: true, writesAfter: 0.3),
                        store: LyricsStore(folder: folder), web: web,
                        spotify: { SpotifyWatcher(log: $0, reader: spotify, find: { 1 }) },
                        system: SystemWatcher(centers: centers, isLocked: isLocked),
                        findNotch: { size in
                            var layout = notch.with(\.self)
                            layout?.textSize = size
                            return layout
                        },
                        readOptions: { asked.with(\.self) })
        spotify.play(from: 20)
    }

    isolated deinit { try? FileManager.default.removeItem(at: folder) }

    /// One invented line every two seconds from the start to the end of the song.
    private nonisolated static let record: Data = {
        let lines = (0..<99).map { String(format: "[%02d:%02d.00] paper boat %d", $0 * 2 / 60, $0 * 2 % 60, $0) }.joined(separator: "\n")
        let record: [String: Any] = ["id": 7, "trackName": "Quiet Lamp", "artistName": "Lamp", "albumName": "Boats", "duration": 200.0,
                                     "instrumental": false, "plainLyrics": "invented", "syncedLyrics": lines]
        return try! JSONSerialization.data(withJSONObject: record)
    }()

    /// The same lines, with a word every 0.45 s. Another song has other words, so that a mix-up would show.
    private nonisolated static let recordWithWords: Data = {
        var record = try! JSONSerialization.jsonObject(with: Stage.record) as! [String: Any]
        let lines = (0..<99).map { number in
            let words = ["'paper '", "'boat '", "'\(number)'"].enumerated().map { "  - text: \($1)\n    start_ms: \(number * 2000 + $0 * 450)\n" }.joined()
            return "- text: paper boat \(number)\n  start_ms: \(number * 2000)\n  words:\n\(words)"
        }
        record["lyricsfile"] = "version: '1.0'\nlines:\n" + lines.joined()
        return try! JSONSerialization.data(withJSONObject: record)
    }()

    /// The line that should be on the shelf now, give or take the moment of a change.
    func isRight(_ slack: Double = 0.06) -> Bool {
        guard case .found(let schedule) = engine.state.lyrics, let cue = engine.display.cue else { return false }
        return [-slack, 0, slack].contains { schedule.cue(at: spotify.position + $0) == cue }
    }

    var isHidden: Bool { !engine.display.isOpen }

    /// Runs the engine until the first line is there.
    func open() async -> Bool {
        engine.start()
        return await until(5) { self.isRight() }
    }

    func announce(_ name: Notification.Name) { centers.workspace.post(name: name, object: nil) }
    func announceEverywhere(_ name: String) { centers.everywhere.post(name: .init(name), object: nil) }

    /// Waits for something to become true. False if it does not in time.
    func until(_ seconds: Double, _ condition: () -> Bool) async -> Bool {
        let end = Engine.now + seconds
        while !condition() {
            guard Engine.now < end else { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    /// True if it holds all the time, looked at every 5 ms.
    func always(for seconds: Double, _ condition: () -> Bool) async -> Bool {
        let end = Engine.now + seconds
        while Engine.now < end {
            guard condition() else { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }
}

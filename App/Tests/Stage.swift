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
        /// By track ID. Every other song is called "Quiet Lamp".
        var titles: [String: String] = [:]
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

    nonisolated func name(_ title: String, for track: String) { state.with { $0.titles[track] = title } }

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
        let (id, title) = state.with { ($0.track, $0.titles[$0.track] ?? "Quiet Lamp") }
        return Track(id: id, title: title, artist: "Lamp", album: "Boats", durationMS: 200_000)
    }
}

nonisolated final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func with<Result>(_ work: (inout Value) -> Result) -> Result { lock.withLock { work(&value) } }
}

extension UserDefaults {
    /// Settings for one test, which go with its folder. By their path, because a store with only a name leaves a file in
    /// the user's Library.
    static func empty(in folder: URL) -> UserDefaults {
        UserDefaults(suiteName: folder.appending(path: "settings").path(percentEncoded: false))!
    }
}

/// The app's engine with everything around it replaced. Nothing is drawn on the screen.
final class Stage {
    static let layout = IslandLayout(notch: CGSize(width: 220, height: 38), centre: 900, screenTop: 1169, textSize: 14)

    let spotify = FakeSpotify()
    let centers = SystemWatcher.Centers(workspace: NotificationCenter(), everywhere: NotificationCenter(), app: NotificationCenter())
    let engine: Engine
    /// Of this stage alone, and empty at first.
    let preferences: Preferences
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
    /// How many times LRCLIB was asked.
    let requests = Locked(0)
    let folder = URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)")

    /// `withWords` is for lyrics with a time for every word.
    init(withWords: Bool = false, drawsAtNotch: Bool = true, isLocked: @escaping @MainActor () -> Bool = { false }) {
        preferences = Preferences(store: .empty(in: folder))
        preferences.drawsAtNotch = drawsAtNotch
        let notch = Locked<IslandLayout?>(Self.layout), asked = Locked(DisplayOptions()), spotify = spotify
        self.notch = notch
        self.asked = asked
        let requests = requests
        let web = LRCLIB(pause: .milliseconds(1)) { request in
            requests.with { $0 += 1 }
            let isSearch = request.url!.path().hasSuffix("search"), title = Self.title(in: request)
            let status = title == Self.songWithoutLyrics && !isSearch ? 404 : 200
            return (isSearch ? Data("[]".utf8) : withWords ? Self.recordWithWords : Self.record(for: title),
                    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        engine = Engine(preferences: preferences, log: EventLog(folder: folder.appending(path: "logs"), writesByItself: true, writesAfter: 0.3),
                        store: LyricsStore(folder: folder), web: web, makePanel: { _ in nil }, findPointer: { .zero },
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

    nonisolated static let songWithoutLyrics = "Empty Harbour"
    /// Nothing is sung before 10 s, and from 20 to 60 s.
    nonisolated static let songWithBreak = "Long Tide"

    private nonisolated static func title(in request: URLRequest) -> String {
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "track_name" }?.value ?? ""
    }

    /// The same record under the title that was asked for.
    private nonisolated static func record(for title: String) -> Data {
        guard title != "Quiet Lamp" else { return record }
        var changed = try! JSONSerialization.jsonObject(with: record) as! [String: Any]
        changed["trackName"] = title
        if title == songWithBreak {
            let starts = Array(stride(from: 10, to: 20, by: 2)) + Array(stride(from: 60, to: 80, by: 2))
            let lines = starts.map { String(format: "[%02d:%02d.00] paper boat %d", $0 / 60, $0 % 60, $0) } + ["[00:20.00]"]
            changed["syncedLyrics"] = lines.sorted().joined(separator: "\n")
        }
        return try! JSONSerialization.data(withJSONObject: changed)
    }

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

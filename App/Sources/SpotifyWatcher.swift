import AppKit
import LyricsCore

/// Notices when Spotify opens and closes, and reads it regularly in between.
final class SpotifyWatcher {
    static let bundleID = "com.spotify.client"

    /// Receives everything that happens, with the time it happened.
    var report: (ShelfState.Event) -> Void = { _ in }
    /// Seconds until the next reading. Asked after every reading.
    var pause: () -> Double = { 1 }
    /// Called right after every reading, and now and then while Spotify is closed. The processor is awake at that
    /// moment, so other regular work costs much less here than on a timer of its own.
    var tick: () -> Void = {}

    let reader: any MusicPlayer
    /// Nil while Spotify is closed.
    private(set) var process: pid_t?
    var isAway = false {
        didSet { if isAway != oldValue { readNow() } }
    }

    private let log: EventLog
    private let find: @MainActor () -> pid_t?
    private var lengths: (trackID: String, seconds: Double)?
    private var sleeping: Task<Void, Never>?
    private var isInAHurry = false
    private var readTimes: [Double] = []

    init(log: EventLog, reader: any MusicPlayer = SpotifyReader(), find: @escaping @MainActor () -> pid_t? = runningSpotify) {
        self.log = log
        self.reader = reader
        self.find = find
    }

    private static func runningSpotify() -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.processIdentifier
    }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(appOpened), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appClosed), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        // Spotify announces track changes, pauses and resumes, but never seeks. This only brings the next reading
        // forward, and nothing depends on it.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(announced), name: .init("com.spotify.client.PlaybackStateChanged"),
            object: nil, suspensionBehavior: .deliverImmediately
        )
        lookForSpotify()
        Task {
            while true {
                if !isAway {
                    if let process { await read(process) }
                    tick()
                }
                await sleep(isAway ? 3600 : process == nil ? 5 : pause())
            }
        }
    }

    func readNow() {
        isInAHurry = true
        sleeping?.cancel()
    }

    func lookForSpotify() {
        if process == nil, let found = find() { opened(found) }
    }

    /// Seconds, if Spotify has announced this song.
    func length(of trackID: String) -> Double? {
        lengths?.trackID == trackID ? lengths?.seconds : nil
    }

    private func opened(_ new: pid_t) {
        process = new
        log.add("spotify opened")
        report(.spotifyOpened)
        readNow()
    }

    @objc private func appOpened(_ notification: Notification) {
        guard let app = app(in: notification) else { return }
        opened(app.processIdentifier)
    }

    @objc private func appClosed(_ notification: Notification) {
        guard let app = app(in: notification), app.processIdentifier == process else { return }
        process = nil
        log.add("spotify closed")
        report(.spotifyClosed)
        // It may have been restarted already.
        lookForSpotify()
    }

    @objc private func announced(_ notification: Notification) {
        let news = notification.userInfo
        log.add("spotify announcement", ["state": news?["Player State"] as? String ?? "none"])
        if let id = news?["Track ID"] as? String, let length = news?["Duration"] as? Double { lengths = (id, length / 1000) }
        readNow()
    }

    private func app(in notification: Notification) -> NSRunningApplication? {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        return app?.bundleIdentifier == Self.bundleID ? app : nil
    }

    private func sleep(_ seconds: Double) async {
        if !isInAHurry {
            let task = Task { _ = try? await Task.sleep(for: .seconds(seconds), tolerance: .zero) }
            sleeping = task
            await task.value
        }
        isInAHurry = false
    }

    private func read(_ process: pid_t) async {
        do {
            let reading = try await reader.reading(from: process)
            guard process == self.process else { return }
            measure(reading)
            report(.reading(reading))
        } catch .trackChanged {
            readNow()
        } catch {
            guard process == self.process else { return }
            if case .refused(let code) = error { log.add("reading failed", ["code": code]) }
            report(.readingFailed(error.kind))
        }
    }

    /// Notes how long readings take, for every 300 of them.
    private func measure(_ reading: PlaybackReading) {
        readTimes.append(reading.duration * 1000)
        guard readTimes.count >= 300 else { return }
        let sorted = readTimes.sorted()
        log.add("readings", ["count": sorted.count, "typicalMS": EventLog.rounded(sorted[sorted.count / 2]),
                             "slow5PercentMS": EventLog.rounded(sorted[sorted.count * 95 / 100])])
        readTimes = []
    }
}

import AppKit
import LyricsCore

/// Notices when Spotify opens and closes, and reads it regularly in between.
final class SpotifyWatcher {
    static let bundleID = "com.spotify.client"

    /// Receives everything that happens, with the time it happened.
    var report: (ShelfState.Event) -> Void = { _ in }
    /// Seconds until the next reading. Asked after every reading.
    var pause: () -> Double = { 1 }

    let reader = SpotifyReader()
    /// Nil while Spotify is closed.
    private(set) var process: pid_t?
    var isAway = false {
        didSet { if isAway != oldValue { readNow() } }
    }

    private let log: EventLog
    private var sleeping: Task<Void, Never>?
    private var isInAHurry = false
    private var readTimes: [Double] = []

    init(log: EventLog) {
        self.log = log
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
                if let process, !isAway { await read(process) }
                await sleep(process == nil || isAway ? 3600 : pause())
            }
        }
    }

    func readNow() {
        isInAHurry = true
        sleeping?.cancel()
    }

    func lookForSpotify() {
        guard process == nil,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first else { return }
        opened(app)
    }

    private func opened(_ app: NSRunningApplication) {
        process = app.processIdentifier
        log.add("spotify opened")
        report(.spotifyOpened)
        readNow()
    }

    @objc private func appOpened(_ notification: Notification) {
        guard let app = app(in: notification) else { return }
        opened(app)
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
        log.add("spotify announcement", ["state": notification.userInfo?["Player State"] as? String ?? "none"])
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

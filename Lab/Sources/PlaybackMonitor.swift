import AppKit
import LyricsCore

/// Keeps the playback clock in step with Spotify, and reports what it notices.
@Observable
final class PlaybackMonitor {
    enum Status: Equatable {
        case starting, notRunning, notAskedYet, denied, noAnswer(Int), stopped, paused, playing
    }

    /// Something Spotify did, with the time at which we knew about it.
    struct Happening {
        enum Kind { case pause, play, seek, trackChange, announcement }
        var kind: Kind
        var time: Double
    }

    private(set) var status = Status.starting
    private(set) var track: SpotifyTrack?
    private(set) var clock = PlaybackClock()
    /// Normally once a second. The pause and seek check looks more often.
    @ObservationIgnored var interval = 1.0
    /// Called after every reading that changed the clock. True means the position jumped.
    @ObservationIgnored var clockChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var observed: (Happening) -> Void = { _ in }

    let reader = SpotifyReader()
    private let log: EventLog
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var readTimes: [Double] = []
    @ObservationIgnored private var differences: [Double] = []

    init(log: EventLog) {
        self.log = log
    }

    static var now: Double { ProcessInfo.processInfo.systemUptime }

    func start() {
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(announced), name: .init("com.spotify.client.PlaybackStateChanged"),
            object: nil, suspensionBehavior: .deliverImmediately
        )
        Task {
            while true {
                await read()
                await wait(clock.needsReading ? 0.06 : interval)
            }
        }
    }

    func readNow() {
        pause?.cancel()
    }

    /// Spotify's own announcement. It only triggers an earlier reading, and nothing depends on it.
    @objc private func announced(_ notification: Notification) {
        observed(Happening(kind: .announcement, time: Self.now))
        log.add("spotify announcement", [
            "state": notification.userInfo?["Player State"] as? String ?? "none",
            "position": notification.userInfo?["Playback Position"] as? Double ?? -1,
        ])
        readNow()
    }

    private func wait(_ seconds: Double) async {
        let task = Task { _ = try? await Task.sleep(for: .seconds(seconds), tolerance: .zero) }
        pause = task
        await task.value
    }

    private func read() async {
        do {
            let reading = try await reader.reading()
            if reading.state != .stopped, reading.trackID != track?.id {
                track = try await reader.track()
                log.add("track", ["length": Double(track?.durationMS ?? 0) / 1000])
            }
            apply(reading)
        } catch .trackChanged {
            readAgainSoon()
        } catch {
            lose(error)
        }
    }

    private func lose(_ failure: SpotifyFailure) {
        if case .other(let code) = failure {
            // Probably a hiccup, so the clock runs on.
            return setStatus(.noAnswer(code))
        }
        setStatus(failure == .notRunning ? .notRunning : failure == .denied ? .denied : .notAskedYet)
        guard track != nil else { return }
        clock = PlaybackClock()
        track = nil
        clockChanged(true)
    }

    private func readAgainSoon() {
        Task {
            _ = try? await Task.sleep(for: .milliseconds(100))
            readNow()
        }
    }

    private func apply(_ reading: PlaybackReading) {
        let before = clock
        let outcome = clock.apply(reading)
        let new: Status = switch reading.state {
        case .playing: .playing
        case .paused: .paused
        case .stopped: .stopped
        }
        setStatus(new)

        let now = Self.now
        switch outcome {
        case .paused:
            observed(Happening(kind: .pause, time: now))
        case .resumed where before.state == .paused:
            observed(Happening(kind: .play, time: now))
        case .seeked:
            observed(Happening(kind: .seek, time: now))
        case .trackChanged, .started:
            observed(Happening(kind: .trackChange, time: now))
        default:
            break
        }

        switch outcome {
        case .steady(let difference), .corrected(let difference):
            if reading.state == .playing { measure(reading, difference) }
        default:
            log.add("clock", ["outcome": "\(outcome)", "position": log.rounded(reading.position)])
        }

        switch outcome {
        case .steady, .tooSlow, .suspectedSeek: break
        case .corrected: clockChanged(false)
        default: clockChanged(true)
        }
    }

    /// Notes how long readings take and how far off the prediction was, for every 30 readings.
    private func measure(_ reading: PlaybackReading, _ difference: Double) {
        readTimes.append(reading.duration * 1000)
        differences.append(abs(difference) * 1000)
        guard readTimes.count >= 30 else { return }
        func percentile(_ values: [Double], _ share: Double) -> Double {
            log.rounded(values.sorted()[min(values.count - 1, Int(Double(values.count) * share))])
        }
        log.add("readings", [
            "interval": interval, "count": readTimes.count,
            "readMS50": percentile(readTimes, 0.5), "readMS95": percentile(readTimes, 0.95),
            "differenceMS50": percentile(differences, 0.5), "differenceMS95": percentile(differences, 0.95),
        ])
        readTimes = []
        differences = []
    }

    private func setStatus(_ new: Status) {
        guard new != status else { return }
        status = new
        log.add("status", ["status": "\(new)"])
    }
}

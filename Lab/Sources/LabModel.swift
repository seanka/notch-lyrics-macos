import AppKit
import ApplicationServices
import AVFoundation
import LyricsCore
import SwiftUI

/// The songs whose two timings disagree. The IDs point at the exact LRCLIB records described in PLAN.md.
nonisolated struct TestSong: Identifiable, Sendable {
    var title: String
    var artist: String
    var hint: String
    var recordID: Int
    /// A second record, if the check compares the word timings of two records and not the two in one.
    var otherRecordID: Int?
    var name: String?

    var id: String { name ?? title }
    /// What the results call the timings: `LyricsRecord.words` first, then `LyricsRecord.lines`.
    var timingNames: (String, String) { otherRecordID == nil ? ("word timing", "line timing") : ("236 s record", "235 s record") }

    static let all = [
        TestSong(title: "Satu Bulan", artist: "Bernadya", hint: "3:20 long", recordID: 6_632_690),
        TestSong(title: "Love Story", artist: "Taylor Swift", hint: "the original from Fearless, not Taylor's Version",
                 recordID: 8202),
        TestSong(title: "Love Story", artist: "Taylor Swift", hint: "the same version as before, 3:56 long",
                 recordID: 8202, otherRecordID: 39_612_131, name: "Love Story, closer match"),
        TestSong(title: "Hati-Hati di Jalan", artist: "Tulus", hint: "from Manusia, 4:02 long", recordID: 34_314_975),
    ]

    func matches(_ track: SpotifyTrack?) -> Bool {
        guard let track else { return false }
        func plain(_ text: String) -> String {
            text.replacing("\u{2010}", with: "-").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        return plain(track.title) == plain(title) && plain(track.artist).contains(plain(artist))
    }
}

enum Check: Int, CaseIterable, Identifiable {
    case notch, look, wishes, permission, signals, timing, fullScreen, headphones, rebuilds, results

    var id: Self { self }

    var title: String {
        switch self {
        case .notch: "Clear the notch"
        case .look: "Choose a look"
        case .wishes: "Songs and wishes"
        case .permission: "Spotify permission"
        case .signals: "Pause and seek"
        case .timing: "Which timing is right"
        case .fullScreen: "Full-screen apps"
        case .headphones: "Headphone delay"
        case .rebuilds: "Three rebuilds"
        case .results: "Results"
        }
    }
}

@Observable
final class LabModel {
    enum SongLyrics {
        case loading, failed(String), ready(LyricsRecord)
    }

    let log = EventLog()
    let monitor: PlaybackMonitor
    let stage: Stage
    private let lrclib = LRCLIB(folder: LabFiles.records)

    var answers = LabFiles.loadAnswers() {
        didSet { LabFiles.save(answers) }
    }
    var check = Check.notch {
        didSet { if check != oldValue { enter(check) } }
    }

    private(set) var output = AudioOutput.current()
    private(set) var dynamicLyricsIsRunning = false
    var userClearedNotch = false
    var notchIsClear: Bool { !dynamicLyricsIsRunning || userClearedNotch }

    private(set) var permission: Int?
    private(set) var isAskingPermission = false

    var song = TestSong.all[0] {
        didSet { showSong() }
    }
    var showsTimingA = true {
        didSet { showSong() }
    }
    private(set) var songLyrics: [String: SongLyrics] = [:]

    private(set) var taps: [Double]?
    private(set) var spaceChanges = 0
    private(set) var timesOffScreen = 0

    @ObservationIgnored private var tapTrackID = ""
    @ObservationIgnored private var recentAnnouncements: [Double] = []
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    static let tapsPerRound = 10
    static let signalsWanted = 3

    init() {
        monitor = PlaybackMonitor(log: log)
        stage = Stage(monitor: monitor, log: log)
        stage.setLook(answers.look ?? .quiet)
        stage.shelf?.showsNextLine = answers.showsNextLine ?? true
        monitor.clockChanged = { [weak self] jumped in
            self?.stage.followClock(jumped: jumped)
            if jumped { self?.showSong() }
        }
        monitor.observed = { [weak self] in self?.note($0) }
    }

    func start() {
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Keeping lyrics on time")
        refreshSurroundings()
        Task {
            let state = await monitor.reader.permission(asking: false)
            permission = state
            answers.launches.append(.init(build: LabFiles.build, codeHash: LabFiles.codeHash, date: .now, permission: state))
            log.add("launch", ["permission": state, "codeHash": LabFiles.codeHash])
            notePrivacyState()
            // The first ordinary readings run before anyone was asked, which shows that they cannot raise the dialog.
            monitor.start()
        }
        Task {
            while true {
                _ = try? await Task.sleep(for: .milliseconds(500))
                refreshSurroundings()
                stage.followMenuBar()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    private func refreshSurroundings() {
        let running = NSWorkspace.shared.runningApplications.contains { $0.localizedName == "Dynamic Lyrics" }
        if running != dynamicLyricsIsRunning {
            dynamicLyricsIsRunning = running
            if running { userClearedNotch = false }
        }
        if !notchIsClear, stage.scene != .empty { stage.clear() }

        let current = AudioOutput.current()
        if current != output {
            output = current
            log.add("output", ["name": current?.name ?? "none", "kind": current?.kind.rawValue ?? "none",
                               "reportedDelayMS": log.rounded(current?.reportedDelayMS ?? 0)])
        }
    }

    /// Records that the app has none of the sensitive permissions while it reads the pointer and the microphone flag.
    private func notePrivacyState() {
        let pointer = NSEvent.mouseLocation
        log.add("privacy", [
            "microphoneInUse": AudioOutput.microphoneInUse().map { $0 ? "yes" : "no" } ?? "unknown",
            "pointerReadable": pointer.x.isFinite,
            "microphonePermission": AVCaptureDevice.authorizationStatus(for: .audio).rawValue,
            "accessibilityPermission": AXIsProcessTrusted(),
            "screenRecordingPermission": CGPreflightScreenCaptureAccess(),
        ])
    }

    // MARK: Moving between checks

    private func enter(_ check: Check) {
        log.add("check", ["name": check.title])
        cancelTaps()
        if check != .fullScreen { stage.fullScreenSetting = .planned }
        monitor.interval = check == .signals ? 0.1 : 1
        monitor.readNow()
        guard notchIsClear else { return stage.clear() }
        switch check {
        case .look, .fullScreen: stage.showPlaceholders()
        case .timing: showSong()
        default: stage.clear()
        }
    }

    func choose(_ look: Look) {
        answers.look = look
        stage.setLook(look)
        log.add("look chosen", ["look": look.rawValue])
    }

    func choose(nextLine: Bool) {
        stage.shelf?.showsNextLine = nextLine
        answers.showsNextLine = nextLine
        log.add("lines chosen", ["next": nextLine])
    }

    func isDone(_ check: Check) -> Bool {
        switch check {
        case .notch: notchIsClear
        case .look: answers.look != nil && answers.showsNextLine != nil
        case .wishes: answers.songs.contains { !$0.isEmpty }
        case .permission: permission == 0
        case .signals: Answers.Signal.Action.allCases.allSatisfy { action in
            answers.signals.count { $0.action == action } >= Self.signalsWanted
        }
        case .timing: TestSong.all.allSatisfy { answers.timing[$0.id]?.verdict != nil }
        case .fullScreen: answers.shelfInFullScreen == false || answers.fullScreenTries?.count == 3
        case .headphones: !tapResults.isEmpty
        case .rebuilds: rebuildsWithPermission >= 3 && answers.sawDialogAfterRebuild != nil
        case .results: false
        }
    }

    // MARK: Permission

    func askPermission() {
        isAskingPermission = true
        log.add("asking permission")
        Task {
            let state = await monitor.reader.permission(asking: true)
            permission = state
            isAskingPermission = false
            log.add("permission answered", ["permission": state])
            monitor.readNow()
        }
    }

    /// Builds that found the permission already in place, not counting the one where it was granted.
    var rebuildsWithPermission: Int {
        let hashes = answers.launches.drop { $0.permission != -1744 }.filter { $0.permission == 0 }.map(\.codeHash)
        let first = answers.launches.first { $0.permission == -1744 }?.codeHash
        return Set(hashes).subtracting([first].compactMap(\.self)).count
    }

    // MARK: Pause and seek

    private func note(_ happening: PlaybackMonitor.Happening) {
        let kind: Answers.Signal.Action
        switch happening.kind {
        case .announcement: return recentAnnouncements.append(happening.time)
        case .trackChange:
            let playing = TestSong.all.filter { $0.matches(monitor.track) }
            if !song.matches(monitor.track), let next = playing.first(where: { answers.timing[$0.id]?.verdict == nil }) ?? playing.first {
                song = next
            }
            return
        case .pause: kind = .pause
        case .play: kind = .play
        case .seek: kind = .seek
        }
        guard check == .signals else { return }
        Task {
            // An announcement can come just before or after we notice the change ourselves.
            _ = try? await Task.sleep(for: .seconds(2))
            let match = recentAnnouncements.last { abs($0 - happening.time) < 0.4 }
            recentAnnouncements.removeAll { $0 < happening.time + 2 }
            let after = match.map { log.rounded($0 - happening.time) }
            answers.signals.append(.init(action: kind, announcedAfter: after))
            log.add("signal", ["action": kind.rawValue, "announced": after != nil, "after": after ?? 0])
        }
    }

    // MARK: Timing

    func loadSong() {
        let song = song
        if case .ready = songLyrics[song.id] { return }
        if case .loading = songLyrics[song.id] { return }
        songLyrics[song.id] = .loading
        Task {
            do {
                var record = try await lrclib.record(song.recordID)
                if let other = song.otherRecordID {
                    let closer = try await lrclib.record(other)
                    record.lines = record.words
                    record.words = closer.words
                    record.duration = closer.duration
                }
                songLyrics[song.id] = .ready(record)
                log.add("record", ["song": song.title, "id": record.id, "length": record.duration,
                                   "firstLine": record.lines.lines.first?.start ?? -1,
                                   "firstWord": record.words.lines.first?.start ?? -1])
            } catch LRCLIBError.status(let code) {
                songLyrics[song.id] = .failed("LRCLIB answered with error \(code).")
            } catch is URLError {
                songLyrics[song.id] = .failed("LRCLIB could not be reached. Check the internet connection.")
            } catch {
                songLyrics[song.id] = .failed("LRCLIB sent something the parser could not read.")
            }
            showSong()
        }
    }

    func timing(a: Bool) -> SyncedLyrics? {
        guard case .ready(let record) = songLyrics[song.id], let answer = answers.timing[song.id] else { return nil }
        return a == answer.aIsWords ? record.words : record.lines
    }

    private func showSong() {
        guard check == .timing, notchIsClear else { return }
        if answers.timing[song.id] == nil { answers.timing[song.id] = .init(aIsWords: .random()) }
        loadSong()
        if song.matches(monitor.track), let lyrics = timing(a: showsTimingA) {
            stage.follow(lyrics)
        } else {
            stage.clear()
        }
    }

    func judge(_ verdict: Answers.TimingAnswer.Verdict) {
        answers.timing[song.id]?.verdict = verdict
        answers.timing[song.id]?.output = output?.kind.rawValue
        log.add("timing judged", ["song": song.title, "verdict": verdict.rawValue,
                                  "aIsWords": answers.timing[song.id]?.aIsWords ?? false,
                                  "output": output?.kind.rawValue ?? "none",
                                  "spotifyLength": Double(monitor.track?.durationMS ?? 0) / 1000])
    }

    // MARK: Full screen

    @objc private func spaceChanged() {
        stage.followMenuBar()
        guard check == .fullScreen, stage.scene == .placeholders else { return }
        Task {
            // Let the switching animation finish first.
            _ = try? await Task.sleep(for: .seconds(1))
            let visible = stage.isOnScreen
            spaceChanges += 1
            if !visible { timesOffScreen += 1 }
            log.add("space changed", ["shelfOnScreen": visible, "setting": stage.fullScreenSetting.rawValue,
                                      "reportedVisible": stage.isReportedVisible, "menuBar": stage.menuBarIsOnScreen,
                                      "top": stage.windowsAtTheTop().map { "\($0.owner) \($0.layer) \($0.frame)" },
                                      "front": NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"])
        }
    }

    // MARK: Taps

    var canTap: Bool { monitor.status == .playing && output != nil }

    func startTaps() {
        guard canTap else { return }
        tapTrackID = monitor.track?.id ?? ""
        taps = []
    }

    func cancelTaps() {
        taps = nil
    }

    /// `time` is when the key went down, which is more exact than when the app got to hear of it.
    func tap(at time: Double) {
        guard var taps, let output, let position = monitor.clock.position(at: time) else { return }
        guard monitor.track?.id == tapTrackID else { return cancelTaps() }
        taps.append(position)
        self.taps = taps
        guard taps.count == Self.tapsPerRound else { return }
        self.taps = nil
        answers.taps.append(.init(output: output, trackID: tapTrackID, positions: taps))
        log.add("taps", ["output": output.name, "kind": output.kind.rawValue,
                         "reportedDelayMS": log.rounded(output.reportedDelayMS),
                         "start": log.rounded(taps[0]), "positions": taps.map(log.rounded)])
    }

    struct TapResult: Identifiable {
        var output: AudioOutput
        var speaker: AudioOutput
        var analysis: TapAnalysis.Result?
        var id: String { output.id }

        /// What macOS says the difference should be.
        var reported: Double { (output.reportedDelayMS - speaker.reportedDelayMS) / 1000 }
    }

    /// One result per pair of headphones, using the song that was also tapped on the speakers.
    var tapResults: [TapResult] {
        let speakers = answers.taps.filter { $0.output.kind == .builtIn }
        let others = Dictionary(grouping: answers.taps.filter { $0.output.kind != .builtIn }, by: \.output.id)
        return others.values.compactMap { rounds in
            guard let trackID = rounds.last?.trackID, let output = rounds.last?.output else { return nil }
            let reference = speakers.filter { $0.trackID == trackID }
            guard let speaker = reference.last?.output else { return nil }
            return TapResult(output: output, speaker: speaker, analysis: TapAnalysis.compare(
                reference: reference.map(\.positions),
                with: rounds.filter { $0.trackID == trackID }.map(\.positions)
            ))
        }
        .sorted { $0.output.name < $1.output.name }
    }

    func removeTaps(_ round: Answers.TapRound) {
        answers.taps.removeAll { $0.id == round.id }
    }
}

import AppKit
import LyricsCore

/// Brings everything together: passes events to `ShelfState` and draws what it says.
@Observable
final class Engine {
    /// Steps of the "earlier or later" setting, in seconds.
    static let delayStep = 0.05

    private(set) var state = ShelfState()
    private(set) var display = ShelfState().display(at: 0)
    private(set) var output: SoundOutput?
    private(set) var isUnsure = false
    private(set) var textSize = Preferences.textSize
    private(set) var drawsAtNotch = false
    private(set) var hasNotch = false
    private(set) var shortcut = Preferences.shortcut
    private(set) var shortcutIsTaken = false

    let log = EventLog()
    @ObservationIgnored let view: IslandView
    @ObservationIgnored private let spotify: SpotifyWatcher
    @ObservationIgnored private let system = SystemWatcher()
    @ObservationIgnored private let sound = SoundWatcher()
    @ObservationIgnored private let service: LyricsService
    @ObservationIgnored private let shortcuts = ShortcutListener()
    @ObservationIgnored private var panel: IslandPanel?

    @ObservationIgnored private var found: FoundLyrics?
    @ObservationIgnored private var songOnScreen: String?
    @ObservationIgnored private var lookup: Task<Void, Never>?
    @ObservationIgnored private var nextChange: Task<Void, Never>?
    /// The latest change was given to Core Animation in advance and takes effect at this time.
    @ObservationIgnored private var handedOverUntil = -Double.infinity
    @ObservationIgnored private var pointer: Task<Void, Never>?
    @ObservationIgnored private var fade = PointerFade()
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var changes = LineChanges()

    /// How long before a change it is handed to Core Animation.
    private static let headStart = 0.05
    private static let startsLookupAfter = 1.0
    private static let retries = [5.0, 15, 60]

    init(service: LyricsService = LyricsService()) {
        self.service = service
        spotify = SpotifyWatcher(log: log)
        let layout = IslandLayout.current(textSize: Preferences.textSize.points)
        hasNotch = layout != nil
        view = IslandView(layout: layout ?? IslandLayout(notch: CGSize(width: 220, height: 38), centre: 0, screenTop: 0,
                                                         textSize: Preferences.textSize.points))
    }

    static var now: Double { ProcessInfo.processInfo.systemUptime }

    func start() {
        log.add("start", ["notch": view.island.notch.width, "hasNotch": hasNotch, "textSize": textSize.rawValue])
        spotify.report = { [unowned self] in send($0) }
        spotify.pause = { [unowned self] in state.playback.nextReading }
        system.awayChanged = { [unowned self] away in
            log.add(away ? "away" : "back")
            send(.away(away))
            spotify.isAway = away
            if !away { spotify.lookForSpotify() }
        }
        system.screensChanged = { [unowned self] in screensChanged() }
        system.spaceChanged = { [unowned self] in noteSpace() }
        shortcuts.pressed = { [unowned self] in toggleHidden() }
        shortcutIsTaken = !shortcuts.listen(for: shortcut)

        system.start()
        spotify.start()
        watchSound()
        if Preferences.drawsAtNotch { setDrawsAtNotch(true) }
    }

    // MARK: What the user can do

    var contact: PlaybackState.Contact { state.playback.contact(at: Self.now) }

    func toggleHidden() {
        log.add("user", ["hides": !state.isHiddenByUser])
        send(.hiddenByUser(!state.isHiddenByUser))
    }

    func setDrawsAtNotch(_ draws: Bool) {
        Preferences.drawsAtNotch = draws
        drawsAtNotch = draws
        if draws, hasNotch {
            let panel = panel ?? IslandPanel(view: view)
            self.panel = panel
            panel.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
        refresh()
    }

    func setTextSize(_ size: Preferences.TextSize) {
        Preferences.textSize = size
        textSize = size
        log.add("text size", ["points": size.rawValue])
        var layout = view.island
        layout.textSize = size.points
        view.change(layout: layout)
        // Other lines have to be split now.
        if let found, let song = songOnScreen { send(.lyrics(.found(schedule(for: found)), trackID: song)) }
        refresh()
    }

    /// Returns false if the shortcut cannot be used.
    func setShortcut(_ new: Shortcut?) {
        shortcutIsTaken = !shortcuts.listen(for: new)
        guard !shortcutIsTaken else {
            _ = shortcuts.listen(for: shortcut)
            return
        }
        shortcut = new
        Preferences.shortcut = new
    }

    /// Off while the user records a new one, or pressing the old one would hide the lyrics.
    func pauseShortcut(_ isPaused: Bool) {
        _ = shortcuts.listen(for: isPaused ? nil : shortcut)
    }

    /// Moves lyrics later on the current sound output, or earlier with a negative number.
    func moveLyrics(by seconds: Double) {
        guard let output else { return }
        // Counted in whole steps, so that ten steps there and back end at exactly zero.
        let steps = ((state.delay + seconds) / Self.delayStep).rounded()
        setDelay(min(max(steps * Self.delayStep, -1), 1), for: output)
    }

    func resetDelay() {
        if let output { setDelay(0, for: output) }
    }

    private func setDelay(_ seconds: Double, for output: SoundOutput) {
        Preferences.setDelay(seconds, for: output.id)
        log.add("sound setting", ["output": output.name, "delay": EventLog.rounded(seconds), "reportedMS": output.reportedDelayMS])
        send(.delay(seconds))
    }

    func askForPermission() async {
        guard let process = spotify.process else { return }
        let answer = await spotify.reader.askPermission(process)
        log.add("permission", ["answer": answer])
        spotify.readNow()
    }

    // MARK: Events

    private func send(_ event: ShelfState.Event) {
        let wasSeeking = state.playback.clock.position(at: Self.now)
        state.handle(event, at: Self.now)
        if case .reading = event, let before = wasSeeking, let after = state.playback.clock.position(at: Self.now),
           abs(after - before) >= 0.25, state.trackID == songOnScreen {
            log.add("jump", ["by": EventLog.rounded(after - before)])
        }
        if state.trackID != songOnScreen { songChanged() }
        refresh()
    }

    private func songChanged() {
        songOnScreen = state.trackID
        found = nil
        isUnsure = false
        lookup?.cancel()
        changes.write(to: log)
        guard let song = state.trackID else { return }
        log.add("song", ["kind": Track.Kind(trackID: song).rawValue])
        if Track.Kind(trackID: song) == .song { lookup = Task { await findLyrics(for: song) } }
    }

    private func findLyrics(for song: String) async {
        if let answer = await service.knownAnswer(for: song) { return use(answer, for: song) }

        // Skipping through a playlist should not send a request for every song.
        try? await Task.sleep(for: .seconds(Self.startsLookupAfter))
        var failures = 0
        while !Task.isCancelled, state.trackID == song {
            guard let process = spotify.process else { return }
            // Another song may have started meanwhile, so the details have to carry the same ID.
            guard let track = try? await spotify.reader.track(from: process), track.id == song else {
                try? await Task.sleep(for: .milliseconds(300))
                continue
            }
            do {
                let asked = Self.now
                let answer = try await service.answer(for: track)
                log.add("lookup", ["took": EventLog.rounded(Self.now - asked)])
                return use(answer, for: song)
            } catch {
                guard !Task.isCancelled, state.trackID == song else { return }
                log.add("lookup failed", ["error": "\(type(of: error)) \((error as NSError).code)"])
                send(.lyrics(.lookupFailed, trackID: song))
                try? await Task.sleep(for: .seconds(Self.retries[min(failures, Self.retries.count - 1)]))
                failures += 1
            }
        }
    }

    private func use(_ answer: LyricsAnswer, for song: String) {
        guard state.trackID == song else { return }
        switch answer {
        case .found(let lyrics):
            found = lyrics
            isUnsure = lyrics.isUnsure
            let schedule = schedule(for: lyrics)
            let scales = schedule.cues.compactMap { $0.current?.scale }
            log.add("lyrics", ["record": lyrics.recordID, "timing": lyrics.lyrics.timing.rawValue, "unsure": lyrics.isUnsure,
                               "lines": lyrics.lyrics.lines.count, "smallestText": scales.min() ?? 1])
            send(.lyrics(.found(schedule), trackID: song))
        case .instrumental: send(.lyrics(.instrumental, trackID: song))
        case .notSynced: send(.lyrics(.notSynced, trackID: song))
        case .notFound: send(.lyrics(.notFound, trackID: song))
        }
    }

    private func schedule(for found: FoundLyrics) -> LineSchedule {
        let size = textSize.points
        let room = IslandLayout.widestShelf - 2 * IslandLayout.textPadding
        return LineSchedule(found.lyrics, splitter: PhraseSplitter(maxWidth: room) { LineText.width($0, size: size) })
    }

    private func watchSound() {
        Task {
            var last: SoundNews?
            while true {
                if !spotify.isAway {
                    let news = await sound.check()
                    if news.output != last?.output { outputChanged(news.output) }
                    if news.listeners != last?.listeners ?? [] {
                        log.add("microphone", ["apps": news.listeners])
                        send(.microphone(inUse: MicrophoneRule.hidesLyrics(listeners: news.listeners)))
                    }
                    last = news
                }
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(200))
            }
        }
    }

    private func outputChanged(_ new: SoundOutput?) {
        let isSameDevice = new?.id == output?.id
        output = new
        guard !isSameDevice else { return }
        let delay = new.map { Preferences.delay(for: $0.id) } ?? 0
        log.add("sound output", ["name": new?.name ?? "none", "delay": EventLog.rounded(delay), "reportedMS": new?.reportedDelayMS ?? 0])
        send(.delay(delay))
    }

    private func screensChanged() {
        let layout = IslandLayout.current(textSize: textSize.points)
        hasNotch = layout != nil
        log.add("screens", ["hasNotch": hasNotch])
        guard let layout else { panel?.orderOut(nil); return }
        view.change(layout: layout)
        panel?.setFrame(layout.windowFrame, display: false)
        if drawsAtNotch { setDrawsAtNotch(true) }
    }

    /// Evidence for the milestone 1 check: is the window gone in full-screen apps?
    private func noteSpace() {
        guard let panel, drawsAtNotch else { return }
        Task {
            // Switching takes a moment.
            try? await Task.sleep(for: .seconds(1))
            log.add("space", ["shelfListed": panel.isListedOnScreen(), "dockListed": IslandPanel.dockIsListed(),
                              "front": NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "unknown"])
        }
    }

    // MARK: Drawing

    /// Draws the present state and plans the next change.
    private func refresh() {
        // A change handed over in advance has not happened yet, but it is already drawn.
        present(at: max(Self.now, handedOverUntil))
        updateActivity()
    }

    private func present(at moment: Double) {
        let new = state.display(at: moment)
        if new.isOpen != display.isOpen || new.reason != display.reason {
            log.add("shelf", ["open": new.isOpen, "reason": new.reason.map { "\($0)" } ?? (new.isOpen ? "line" : "long break")])
        }
        display = new
        var picture = IslandView.Picture(trackID: new.trackID, cue: new.cue, width: view.picture.width)
        if case .found(let schedule) = state.lyrics { picture.width = view.island.shelfWidth(forLine: schedule.widestLine) }
        view.show(picture, at: moment)
        watchPointer(while: new.isOpen && drawsAtNotch)
        plan(new.changesAt)
    }

    private func plan(_ change: Double?) {
        nextChange?.cancel()
        guard let change else { return }
        nextChange = Task {
            // Repeated, because the Mac may have slept meanwhile, which this clock does not count.
            while change - Self.headStart - Self.now > 0.001 {
                // Without a tolerance of zero, macOS may wake us more than 100 ms late.
                try? await Task.sleep(for: .seconds(change - Self.headStart - Self.now), tolerance: .zero)
                if Task.isCancelled { return }
            }
            let index = display.cue?.index
            handedOverUntil = change
            present(at: change)
            if display.cue?.index != index { changes.note(late: Self.now - change) }
        }
    }

    /// Looks at the pointer ten times a second while the shelf is open. Waiting for movements would miss drags.
    private func watchPointer(while isOpen: Bool) {
        guard isOpen != (pointer != nil) else { return }
        pointer?.cancel()
        pointer = nil
        guard isOpen else {
            fade = PointerFade()
            view.setFaded(false)
            return
        }
        pointer = Task {
            while !Task.isCancelled {
                let area = view.island.shelfFrame(width: view.picture.width).insetBy(dx: -8, dy: -8)
                fade.update(isNear: area.contains(NSEvent.mouseLocation), at: Self.now)
                view.setFaded(fade.isFaded)
                try? await Task.sleep(for: .milliseconds(100), tolerance: .milliseconds(20))
            }
        }
    }

    /// While music plays, macOS must not slow this app down. The Mac may still go to sleep.
    private func updateActivity() {
        let isPlaying = state.trackID != nil && state.playback.pausedSince == nil && !spotify.isAway
        if isPlaying, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Showing lyrics in time")
        } else if !isPlaying, let running = activity {
            ProcessInfo.processInfo.endActivity(running)
            activity = nil
        }
    }
}

/// Counts how late line changes reach Core Animation. Early enough counts as zero, because then they start on time.
struct LineChanges {
    private var lateMS: [Double] = []

    mutating func note(late seconds: Double) {
        lateMS.append(max(seconds, 0) * 1000)
    }

    /// One entry per song.
    mutating func write(to log: EventLog) {
        guard !lateMS.isEmpty else { return }
        log.add("line changes", ["count": lateMS.count, "late": lateMS.count { $0 > 0 }, "over20ms": lateMS.count { $0 > 20 },
                                 "latestMS": EventLog.rounded(lateMS.max()!)])
        lateMS = []
    }
}

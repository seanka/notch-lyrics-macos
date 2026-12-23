import AppKit
import LyricsCore
import LyricsLibrary

/// Brings everything together: passes events to `ShelfState` and draws what it says.
///
/// The settings window follows what is observed here. The state of the shelf is not, because it changes with every
/// reading.
@Observable
final class Engine {
    @ObservationIgnored private(set) var state = ShelfState()
    @ObservationIgnored private(set) var display = ShelfState().display(at: 0)
    private(set) var contact = PlaybackState.Contact.closed
    private(set) var output: SoundOutput?
    /// Seconds by which lyrics appear later on the present sound output.
    private(set) var delay = 0.0
    /// The lyrics of the current song. Nil if there are none.
    @ObservationIgnored private(set) var found: FoundLyrics? {
        // The only place where the title changes, so it always belongs to these lyrics. Worked out once per song.
        didSet { if found?.track != oldValue?.track { title = found.flatMap { SongTitle($0.track) } } }
    }
    @ObservationIgnored private var title: SongTitle?
    /// Called when `delay`, the shift of the song, or what they belong to may have changed.
    @ObservationIgnored var timingChanged: () -> Void = {}
    /// Why these lyrics, or why none.
    @ObservationIgnored private(set) var explanation: String?
    @ObservationIgnored private(set) var wrongLyrics = WrongLyrics.ready
    private(set) var looksUpOnline: Bool
    private(set) var textSize: Preferences.TextSize
    private(set) var highlightsWords: Bool
    private(set) var showsTitle: Bool
    /// While this is off, nothing is looked up.
    private(set) var drawsAtNotch: Bool
    private(set) var hasNotch = false
    private(set) var shortcut: Shortcut?
    private(set) var shortcutIsTaken = false
    /// What is wrong with the file that holds the user's corrections, if anything.
    @ObservationIgnored private(set) var correctionsProblem: StorageNews?

    /// What "Wrong Lyrics" can do for the current song.
    enum WrongLyrics {
        case ready, searching
        /// Every version that fits has been offered.
        case noneLeft
        case failed
    }

    let log: EventLog
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored let view: IslandView
    @ObservationIgnored private let spotify: SpotifyWatcher
    @ObservationIgnored private let system: SystemWatcher
    @ObservationIgnored private let sound = SoundWatcher()
    @ObservationIgnored private let findNotch: (Double) -> IslandLayout?
    @ObservationIgnored private let readOptions: () -> DisplayOptions
    @ObservationIgnored private let makePanel: (IslandView) -> IslandPanel?
    @ObservationIgnored private let findPointer: () -> CGPoint
    @ObservationIgnored private let service: LyricsService
    @ObservationIgnored private let shortcuts = ShortcutListener()
    @ObservationIgnored private var panel: IslandPanel?

    @ObservationIgnored private let storage: AsyncStream<StorageNews>
    @ObservationIgnored private var songOnScreen: String?
    @ObservationIgnored private var lookup: Task<Void, Never>?
    @ObservationIgnored private var savingShift: Task<Void, Never>?
    @ObservationIgnored private var nextChange: Task<Void, Never>?
    /// What `nextChange` waits for.
    @ObservationIgnored private var changePlannedAt: Double?
    /// The latest change was given to Core Animation in advance and takes effect at this time.
    @ObservationIgnored private var handedOverUntil = -Double.infinity
    @ObservationIgnored private var pointer: (any DispatchSourceTimer)?
    @ObservationIgnored private var fade = PointerFade()
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var changes = LineChanges()
    @ObservationIgnored private var soundCheck: Task<Void, Never>?
    @ObservationIgnored private var soundCheckedAt = -Double.infinity
    @ObservationIgnored private var listeners: [String] = []

    /// How long before a change it is handed to Core Animation.
    private static let headStart = 0.05

    /// A song counts as skipped if this much of it was left, in seconds. Spotify can blend songs for up to 12.
    private static let skippedFrom = 15.0

    /// Seconds between two readings of Spotify while nothing is drawn. Only the settings need them then.
    private static let slowPause = 4.0

    /// Tests replace whatever would reach the network, Spotify, the user's files and settings, the screen or the rest of the Mac.
    init(preferences: Preferences = Preferences(), log: EventLog = EventLog(), store: LyricsStore = LyricsStore(folder: LyricsStore.defaultFolder),
         web: LRCLIB = LRCLIB(version: AppVersion.number), makePanel: @escaping (IslandView) -> IslandPanel? = { IslandPanel(view: $0) },
         findPointer: @escaping () -> CGPoint = { NSEvent.mouseLocation },
         spotify: (EventLog) -> SpotifyWatcher = { SpotifyWatcher(log: $0) }, system: SystemWatcher = SystemWatcher(),
         findNotch: @escaping (Double) -> IslandLayout? = { IslandLayout.current(textSize: $0) },
         readOptions: @escaping () -> DisplayOptions = { .current }) {
        self.preferences = preferences
        looksUpOnline = preferences.looksUpOnline
        textSize = preferences.textSize
        highlightsWords = preferences.highlightsWords
        showsTitle = preferences.showsTitle
        drawsAtNotch = preferences.drawsAtNotch
        shortcut = preferences.shortcut
        self.log = log
        let (storage, storageNews) = AsyncStream.makeStream(of: StorageNews.self)
        service = LyricsService(store: store, web: web, onStorage: { storageNews.yield($0) })
        self.storage = storage
        self.makePanel = makePanel
        self.findPointer = findPointer
        self.spotify = spotify(log)
        self.system = system
        self.findNotch = findNotch
        self.readOptions = readOptions
        let notch = findNotch(preferences.textSize.points)
        hasNotch = notch != nil
        var layout = notch ?? IslandLayout(notch: CGSize(width: 220, height: 38), centre: 0, screenTop: 0, textSize: preferences.textSize.points)
        layout.showsTitle = preferences.showsTitle
        view = IslandView(layout: layout, options: readOptions())
    }

    static var now: Double { ProcessInfo.processInfo.systemUptime }

    func start() {
        let details: [String: Any] = ["notch": view.island.notch.width, "hasNotch": hasNotch, "textSize": textSize.rawValue]
        log.add("start", details.merging(EventLog.identity) { $1 })
        // At once, or a crash right after the start would leave no trace.
        log.write()
        spotify.report = { [unowned self] in send($0) }
        spotify.pause = { [unowned self] in drawsAtNotch ? state.playback.nextReading : max(state.playback.nextReading, Self.slowPause) }
        spotify.tick = { [unowned self] in checkSound() }
        system.awayChanged = { [unowned self] away in
            log.add(away ? "away" : "back")
            spotify.isAway = away
            send(.away(away))
            guard !away else {
                // The Mac may lose its power before it wakes.
                log.write()
                return
            }
            spotify.lookForSpotify()
            // A lid that was closed may have moved everything, with nobody listening.
            screensChanged()
        }
        system.screensChanged = { [unowned self] in screensChanged() }
        system.displayOptionsChanged = { [unowned self] in displayOptionsChanged() }
        system.spaceChanged = { [unowned self] in noteSpace() }
        shortcuts.pressed = { [unowned self] in toggleHidden() }
        shortcutIsTaken = !shortcuts.listen(for: shortcut)

        system.start()
        Task {
            // Settled before the first song, or a request could slip through.
            await service.allowLookups(drawsAtNotch && looksUpOnline)
            spotify.start()
        }
        Task { [weak self, storage] in
            for await news in storage { self?.note(news) }
        }
        guard drawsAtNotch else { return }
        placePanel()
        refresh()
    }

    private func note(_ news: StorageNews) {
        log.add(news == .correctionsSaved ? "saving works again" : "saving failed", ["problem": news.rawValue])
        switch news {
        case .correctionsNotRead, .correctionsNotSaved: correctionsProblem = news
        case .correctionsSaved: correctionsProblem = nil
        case .lyricsNotSaved: break
        }
    }

    /// The last thing the app does. A log without this entry comes from an app that ended in another way.
    func stop(byMac: Bool) {
        changes.write(to: log)
        log.add("quit", ["byMac": byMac])
        log.write(waits: true)
    }

    // MARK: What the user can do

    func toggleHidden() {
        log.add("user", ["hides": !state.isHiddenByUser])
        send(.hiddenByUser(!state.isHiddenByUser))
    }

    func setDrawsAtNotch(_ draws: Bool) {
        preferences.drawsAtNotch = draws
        drawsAtNotch = draws
        placePanel()
        refresh()
        settleLookups()
        if draws { spotify.readNow() }
    }

    private func placePanel() {
        guard drawsAtNotch, hasNotch else {
            panel?.orderOut(nil)
            return
        }
        guard let panel = panel ?? makePanel(view) else { return }
        self.panel = panel
        if panel.frame != view.island.windowFrame { panel.setFrame(view.island.windowFrame, display: false) }
        panel.orderFrontRegardless()
    }

    func setTextSize(_ size: Preferences.TextSize) {
        preferences.textSize = size
        textSize = size
        log.add("text size", ["points": size.rawValue])
        var layout = view.island
        layout.textSize = size.points
        view.change(layout: layout, options: view.options)
        // Other lines have to be split now.
        if let found, let song = songOnScreen { send(.lyrics(.found(schedule(for: found)), trackID: song)) }
        refresh()
    }

    func setHighlightsWords(_ highlights: Bool) {
        preferences.highlightsWords = highlights
        highlightsWords = highlights
        log.add("highlight words", ["on": highlights])
        refresh()
    }

    /// The width stays the same, and so do the phrases. Only the height changes.
    func setShowsTitle(_ shows: Bool) {
        preferences.showsTitle = shows
        showsTitle = shows
        log.add("song title", ["on": shows])
        var layout = view.island
        layout.showsTitle = shows
        view.change(layout: layout, options: view.options)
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
        preferences.shortcut = new
    }

    /// Off while the user records a new one, or pressing the old one would hide the lyrics.
    func pauseShortcut(_ isPaused: Bool) {
        _ = shortcuts.listen(for: isPaused ? nil : shortcut)
    }

    /// Moves lyrics later on the current sound output, or earlier with a negative number.
    func moveLyrics(by seconds: Double) {
        setDelay(TimingStep.move(delay, by: seconds, upTo: TimingStep.farthestOnOutput))
    }

    func resetDelay() { setDelay(0) }

    private func setDelay(_ seconds: Double) {
        guard let output, seconds != delay else { return }
        preferences.setDelay(seconds, for: output.id)
        log.add("sound setting", ["output": output.name, "delay": EventLog.rounded(seconds), "reportedMS": output.reportedDelayMS])
        state.handle(.movedByUser, at: Self.now)
        send(.delay(seconds))
        timingChanged()
    }

    // MARK: Corrections for the current song

    /// Shows the next version that fits, and remembers it for this song.
    func showOtherLyrics() {
        guard let song = songOnScreen, wrongLyrics != .searching else { return }
        wrongLyrics = .searching
        Task {
            var after = WrongLyrics.ready
            do {
                if let answer = try await service.nextVersion(for: song) {
                    use(answer, for: song)
                } else {
                    after = .noneLeft
                }
            } catch {
                after = .failed
            }
            log.add("wrong lyrics", ["result": "\(after)", "record": found?.version.recordID ?? 0])
            if songOnScreen == song { wrongLyrics = after }
        }
    }

    func hideLyricsForSong() {
        guard let song = songOnScreen else { return }
        log.add("hidden for song")
        Task {
            use(await service.hide(song), for: song)
        }
    }

    /// Forgets "Wrong Lyrics" and "Hide" for this song.
    func useOwnChoice() {
        guard let song = songOnScreen else { return }
        log.add("own choice")
        Task {
            let answer = await service.useOwnChoice(for: song)
            guard songOnScreen == song else { return }
            wrongLyrics = .ready
            if let answer { use(answer, for: song) } else { startLookup() }
        }
    }

    /// Moves lyrics later in this song, or earlier with a negative number.
    func moveLyricsInSong(by seconds: Double) {
        guard let found else { return }
        setShift(TimingStep.move(found.shift, by: seconds, upTo: TimingStep.farthestInSong))
    }

    func resetShift() { setShift(0) }

    /// Shown at once, and saved afterwards.
    private func setShift(_ seconds: Double) {
        guard let song = songOnScreen, let version = found?.version, seconds != found?.shift else { return }
        found?.shift = seconds
        log.add("song setting", ["shift": EventLog.rounded(seconds)])
        // One after the other, or an older value could be saved last.
        savingShift = Task { [savingShift] in
            await savingShift?.value
            await service.setShift(seconds, for: version, of: song)
        }
        state.handle(.movedByUser, at: Self.now)
        send(.shift(seconds, trackID: song))
        timingChanged()
    }

    // MARK: Saved lyrics

    func setLooksUpOnline(_ looksUp: Bool) {
        preferences.looksUpOnline = looksUp
        looksUpOnline = looksUp
        log.add("online lookup", ["on": looksUp])
        settleLookups()
    }

    private func settleLookups() {
        Task {
            await service.allowLookups(drawsAtNotch && looksUpOnline)
            // A song that has no answer yet gets one now.
            switch state.lyrics {
            case nil, .lookupFailed, .lookupsOff: startLookup()
            default: break
            }
        }
    }

    func setSavesLog(_ saves: Bool) {
        preferences.savesLog = saves
        log.setWritesByItself(saves)
    }

    func savedCounts() async -> (songs: Int, corrections: Int) {
        (await service.savedSongs, await service.correctedSongs)
    }

    func clearSavedLyrics(corrections: Bool) async throws {
        try await service.clear(corrections: corrections)
        log.add("cleared", ["corrections": corrections])
    }

    func askForPermission() async {
        guard let process = spotify.process else { return }
        let answer = await spotify.reader.askPermission(process)
        log.add("permission", ["answer": answer])
        spotify.readNow()
    }

    // MARK: Events

    private func send(_ event: ShelfState.Event) {
        let positionBefore = state.playback.clock.position(at: Self.now)
        let song = state.trackID
        state.handle(event, at: Self.now)
        if case .reading = event, let before = positionBefore, let after = state.playback.clock.position(at: Self.now),
           abs(after - before) >= 0.25, state.trackID == songOnScreen {
            log.add("jump", ["by": EventLog.rounded(after - before)])
        }
        if state.trackID != songOnScreen {
            let left = song.flatMap { spotify.length(of: $0) }.flatMap { length in positionBefore.map { length - $0 } }
            songChanged(left: left)
        }
        refresh()
    }

    /// `left` is how much of the song before was still to come, if anybody knows.
    private func songChanged(left: Double?) {
        songOnScreen = state.trackID
        found = nil
        explanation = nil
        wrongLyrics = .ready
        changes.write(to: log)
        if let song = state.trackID {
            var details: [String: Any] = ["kind": Track.Kind(trackID: song).rawValue]
            if let left { details["skipped"] = left > Self.skippedFrom }
            log.add("song", details)
        }
        startLookup()
        timingChanged()
    }

    private func startLookup() {
        lookup?.cancel()
        guard let song = songOnScreen, Track.Kind(trackID: song) == .song else { return }
        lookup = Task {
            await service.follow(song) { await self.details(of: song) } report: { await self.take($0, for: song) }
        }
    }

    /// Nil only if the song is not playing any more.
    private func details(of song: String) async -> Track? {
        while !Task.isCancelled, songOnScreen == song, let process = spotify.process {
            // Another song may have started meanwhile, so the details have to carry the same ID.
            if let track = try? await spotify.reader.track(from: process), track.id == song { return track }
            try? await Task.sleep(for: .milliseconds(300))
        }
        return nil
    }

    private func take(_ news: LyricsNews, for song: String) {
        switch news {
        case .answer(let answer):
            use(answer, for: song)
        case .failed(let error):
            guard songOnScreen == song else { return }
            log.add("lookup failed", ["error": "\(type(of: error)) \((error as NSError).code)"])
            send(.lyrics(.lookupFailed, trackID: song))
        }
    }

    private func use(_ answer: LyricsAnswer, for song: String) {
        guard songOnScreen == song else { return }
        explanation = answer.explanation
        found = nil
        defer { timingChanged() }
        switch answer.content {
        case .found(let lyrics):
            found = lyrics
            let schedule = schedule(for: lyrics)
            let scales = schedule.cues.compactMap { $0.current?.scale }
            log.add("lyrics", ["record": lyrics.version.recordID, "timing": lyrics.version.lyrics.timing.rawValue, "unsure": lyrics.isUnsure,
                               "chosenByUser": lyrics.isUsersChoice, "shift": EventLog.rounded(lyrics.shift),
                               "lines": lyrics.version.lyrics.lines.count, "smallestText": scales.min() ?? 1])
            // Drawn together with the lyrics it belongs to.
            state.handle(.shift(lyrics.shift, trackID: song), at: Self.now)
            send(.lyrics(.found(schedule), trackID: song))
        case .instrumental: send(.lyrics(.instrumental, trackID: song))
        case .notSynced: send(.lyrics(.notSynced, trackID: song))
        case .notFound: send(.lyrics(.notFound, trackID: song))
        case .hiddenByUser: send(.lyrics(.hiddenForSong, trackID: song))
        case .lookupsOff: send(.lyrics(.lookupsOff, trackID: song))
        }
    }

    private func schedule(for found: FoundLyrics) -> LineSchedule {
        let size = textSize.points
        let room = IslandLayout.widestShelf - 2 * IslandLayout.textPadding
        let splitter = PhraseSplitter(maxWidth: room, smallestScale: IslandLayout.smallestText / size) { LineText.width($0, size: size) }
        return LineSchedule(found.version.lyrics, splitter: splitter)
    }

    /// Once a second, together with the readings. More of them after a jump are no reason to check the sound more often.
    private func checkSound() {
        guard soundCheck == nil, Self.now - soundCheckedAt >= 0.9 else { return }
        soundCheckedAt = Self.now
        // Not waited for, so that a sound system that hangs cannot stop the readings.
        soundCheck = Task {
            let news = await sound.check()
            soundCheck = nil
            if news.output != output { outputChanged(news.output) }
            if news.listeners != listeners {
                listeners = news.listeners
                log.add("microphone", ["apps": listeners])
                send(.microphone(inUse: MicrophoneRule.hidesLyrics(listeners: listeners)))
            }
        }
    }

    private func outputChanged(_ new: SoundOutput?) {
        let isSameDevice = new?.id == output?.id
        output = new
        defer { timingChanged() }
        guard !isSameDevice else { return }
        let delay = new.map { preferences.delay(for: $0.id) } ?? 0
        log.add("sound output", ["name": new?.name ?? "none", "delay": EventLog.rounded(delay), "reportedMS": new?.reportedDelayMS ?? 0])
        send(.delay(delay))
    }

    private func screensChanged() {
        var layout = findNotch(textSize.points)
        layout?.showsTitle = showsTitle
        if hasNotch != (layout != nil) { hasNotch.toggle() }
        log.add("screens", ["hasNotch": hasNotch])
        if let layout { view.change(layout: layout, options: view.options) }
        placePanel()
        refresh()
    }

    private func displayOptionsChanged() {
        let options = readOptions()
        log.add("display options", ["reducesMotion": options.reducesMotion, "increasesContrast": options.increasesContrast])
        view.change(layout: view.island, options: options)
        refresh()
    }

    /// Evidence for the milestone 1 check: is the window gone in full-screen apps?
    private func noteSpace() {
        guard let panel, drawsAtNotch else { return }
        Task {
            // Switching takes a moment.
            try? await Task.sleep(for: .seconds(1))
            // Without the name of the app in front, which is nobody's business. No Dock means full screen.
            log.add("space", ["shelfListed": panel.isListedOnScreen(), "dockListed": IslandPanel.dockIsListed()])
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
        // Only told to the settings window if something is different.
        if contact != state.playback.contact(at: moment) { contact = state.playback.contact(at: moment) }
        if delay != state.delay { delay = state.delay }
        var picture = IslandView.Picture(trackID: new.trackID, cue: new.cue, width: view.picture.width)
        if case .found(let schedule) = state.lyrics { picture.width = view.island.shelfWidth(forLine: schedule.widestLine) }
        if highlightsWords, new.cue?.current?.words.isEmpty == false { (picture.time, picture.later) = (new.time, new.later) }
        // There is no cue unless the lyrics of this very song are there, so the title cannot come from another one.
        if showsTitle, new.cue != nil { picture.title = title }
        view.show(picture, at: moment)
        watchPointer(while: picture.extent != .closed && drawsAtNotch && hasNotch)
        plan(new.changesAt)
    }

    private func plan(_ change: Double?) {
        // Most readings change nothing.
        guard change != changePlannedAt else { return }
        nextChange?.cancel()
        changePlannedAt = change
        guard let change else { return }
        nextChange = Task {
            // Repeated, because the Mac may have slept meanwhile, which this clock does not count.
            while change - Self.headStart - Self.now > 0.001 {
                // Without a tolerance of zero, macOS may wake us more than 100 ms late.
                try? await Task.sleep(for: .seconds(change - Self.headStart - Self.now), tolerance: .zero)
                if Task.isCancelled { return }
            }
            changePlannedAt = nil
            let index = display.cue?.index
            handedOverUntil = change
            present(at: change)
            if display.cue?.index != index { changes.note(late: Self.now - change) }
        }
    }

    /// Looks at the pointer ten times a second while there is something in its way. Waiting for movements would miss drags.
    private func watchPointer(while isOpen: Bool) {
        guard isOpen != (pointer != nil) else { return }
        pointer?.cancel()
        pointer = nil
        guard isOpen else {
            fade.shelfClosed()
            view.setFaded(false)
            return
        }
        // A dispatch timer, because ten sleeping tasks a second take twice as much processor time.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(20))
        timer.setEventHandler { [unowned self] in
            MainActor.assumeIsolated { lookAtPointer() }
        }
        timer.activate()
        pointer = timer
    }

    private func lookAtPointer() {
        let place = findPointer()
        let area = view.island.shelfFrame(view.size).insetBy(dx: -8, dy: -8)
        fade.update(x: place.x, y: place.y, isNear: area.contains(place), at: Self.now)
        view.setFaded(fade.isFaded)
    }

    /// While music plays, macOS must not slow this app down. The Mac may still go to sleep.
    private func updateActivity() {
        let isPlaying = state.trackID != nil && state.playback.pausedSince == nil && !spotify.isAway
        if isPlaying != (activity != nil) { log.add("music", ["playing": isPlaying]) }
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

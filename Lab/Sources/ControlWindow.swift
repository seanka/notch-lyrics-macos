import SwiftUI

/// Walks through the checks one at a time.
struct ControlWindow: View {
    @Bindable var model: LabModel

    var body: some View {
        HStack(spacing: 0) {
            List(Check.allCases, selection: Binding { model.check } set: { model.check = $0 ?? model.check }) { check in
                Label {
                    Text(check.title)
                } icon: {
                    Image(systemName: model.isDone(check) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(model.isDone(check) ? "Done" : "To do")
                }
            }
            .listStyle(.sidebar)
            .frame(width: 200)

            Divider()

            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(model.check.title).font(.title2.bold())
                        page
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                }
                Divider()
                HStack {
                    SpotifyStatus(model: model)
                    Spacer()
                    Button("Back") { step(-1) }.disabled(model.check == Check.allCases.first)
                    Button("Next") { step(1) }.disabled(model.check == Check.allCases.last)
                }
                .padding(12)
            }
        }
        .frame(minWidth: 720, minHeight: 540)
    }

    @ViewBuilder private var page: some View {
        switch model.check {
        case .notch: NotchPage(model: model)
        case .look: NeedsClearNotch(model: model) { LookPage(model: model) }
        case .wishes: WishesPage(model: model)
        case .permission: PermissionPage(model: model)
        case .signals: SignalsPage(model: model)
        case .timing: NeedsClearNotch(model: model) { TimingPage(model: model) }
        case .fullScreen: NeedsClearNotch(model: model) { FullScreenPage(model: model) }
        case .headphones: HeadphonesPage(model: model)
        case .rebuilds: RebuildsPage(model: model)
        case .results: ResultsPage(model: model)
        }
    }

    private func step(_ change: Int) {
        model.check = Check(rawValue: model.check.rawValue + change) ?? model.check
    }
}

/// What the app currently knows about Spotify, visible during every check.
private struct SpotifyStatus: View {
    var model: LabModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(1).monospacedDigit()
        }
    }

    private var text: String {
        let position = model.monitor.clock.position(at: PlaybackMonitor.now).map(minutes) ?? ""
        let title = model.monitor.track?.title ?? ""
        return switch model.monitor.status {
        case .starting: "Looking for Spotify"
        case .notRunning: "Spotify is not running"
        case .notAskedYet: "No permission to read Spotify yet"
        case .denied: "macOS blocks reading Spotify"
        case .noAnswer(let code): "Spotify does not answer (\(code))"
        case .stopped: "Spotify has nothing loaded"
        case .paused: "Paused at \(position): \(title)"
        case .playing: "\(position) \(title)"
        }
    }
}

func minutes(_ seconds: Double) -> String {
    let whole = Int(max(seconds, 0))
    return String(format: "%d:%02d", whole / 60, whole % 60)
}

private func milliseconds(_ seconds: Double) -> String {
    "\(Int((seconds * 1000).rounded())) ms"
}

private struct NeedsClearNotch<Content: View>: View {
    var model: LabModel
    @ViewBuilder var content: Content

    var body: some View {
        if model.notchIsClear {
            content
        } else {
            Text("This check draws under the notch, and Dynamic Lyrics may still be drawing there.")
            Button("Go to \"Clear the notch\"") { model.check = .notch }
        }
    }
}

/// A question only the user can answer, with the answer staying visible.
private struct YesNo: View {
    var question: String
    @Binding var answer: Bool?

    var body: some View {
        Picker(question, selection: $answer) {
            Text("Yes").tag(true as Bool?)
            Text("No").tag(false as Bool?)
        }
        .pickerStyle(.radioGroup)
        .horizontalRadioGroupLayout()
    }
}

// MARK: Pages

private struct NotchPage: View {
    @Bindable var model: LabModel

    var body: some View {
        if model.dynamicLyricsIsRunning {
            Text("Dynamic Lyrics is running, and two apps cannot both draw at the notch.")
            Text("Switch off its island in its own settings, or quit it. This app will not touch it.")
            Toggle("Nothing is drawn at the notch now", isOn: $model.userClearedNotch)
        } else {
            Text("Dynamic Lyrics is not running, so the notch is free. Choose Next.")
        }
        if model.stage.shelf == nil {
            Text("No screen with a notch was found. Open the lid, then open this app again.")
        }
    }
}

private struct LookPage: View {
    @Bindable var model: LabModel
    @State private var shown = Look.quiet

    var body: some View {
        Text("Look at the notch. Select a look to see it there, with invented lines. Take your time, and look at other windows too.")
        Picker("Look", selection: $shown) {
            ForEach(Look.allCases) { look in
                VStack(alignment: .leading) {
                    Text(look.name)
                    Text(look.summary).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
                .tag(look)
            }
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        .onAppear { shown = model.answers.look ?? .quiet }
        .onChange(of: shown) { model.stage.setLook(shown) }

        Picker("Lines", selection: Binding { model.stage.shelf?.showsNextLine ?? true } set: { model.choose(nextLine: $0) }) {
            Text("Two: this line and the next one").tag(true)
            Text("One: only this line").tag(false)
        }
        .pickerStyle(.radioGroup)
        if model.answers.showsNextLine == nil {
            Button("Keep two lines") { model.choose(nextLine: true) }
        }

        HStack {
            Toggle("Change lines by itself", isOn: Bindable(model.stage).changesPlaceholders)
            Button("Next line") { model.stage.nextPlaceholder() }
            Button("Open or close") { model.stage.toggleShelf() }
        }
        Button("Choose \(shown.name)") { model.choose(shown) }
            .buttonStyle(.borderedProminent)
        if let look = model.answers.look {
            Text("Chosen: \(look.name). You can still change your mind.")
        }
    }
}

private struct WishesPage: View {
    @Bindable var model: LabModel

    var body: some View {
        Text("Which songs does Dynamic Lyrics get wrong, or not find? They become test songs for this app.")
        Form {
            ForEach(model.answers.songs.indices, id: \.self) { index in
                TextField("Song \(index + 1)", text: $model.answers.songs[index], prompt: Text("Title, artist, what goes wrong"))
            }
        }
        Text("What bothers you about how Dynamic Lyrics looks? You can leave this empty.")
        TextEditor(text: $model.answers.lookNotes)
            .font(.body)
            .frame(height: 70)
            .border(.separator)
            .accessibilityLabel("What bothers you about how Dynamic Lyrics looks")
    }
}

private struct PermissionPage: View {
    @Bindable var model: LabModel

    var body: some View {
        Text("macOS has to let this app control Spotify. That is Apple's wording. The app only reads what is playing.")
        switch model.permission {
        case nil:
            Text("Checking the permission.")
        case 0:
            Text("Allowed. The app can read Spotify.")
            YesNo(question: "Did macOS show a dialog about Spotify?", answer: $model.answers.sawPermissionDialog)
        case -1743:
            Text("Not allowed. You can change this in System Settings, under Privacy & Security, Automation.")
            Button("Open that settings page") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            }
        case -600:
            Text("Spotify is not running. Open it, then check again.")
            askButton("Check again")
        default:
            Text("macOS has not asked you yet. Click the button, then answer the dialog.")
            askButton("Ask for permission")
        }
    }

    private func askButton(_ title: String) -> some View {
        Button(model.isAskingPermission ? "Waiting for your answer" : title) { model.askPermission() }
            .buttonStyle(.borderedProminent)
            .disabled(model.isAskingPermission)
    }
}

private struct SignalsPage: View {
    var model: LabModel

    private let names: [Answers.Signal.Action: String] = [
        .pause: "Press pause", .play: "Press play", .seek: "Click another spot in the song",
    ]

    var body: some View {
        Text("In Spotify, start a song. Then do each of these three times, in any order, and wait about 4 seconds after each one.")
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
            GridRow {
                Text("In Spotify")
                Text("Noticed")
                Text("Announced by Spotify")
            }
            .foregroundStyle(.secondary)
            ForEach(Answers.Signal.Action.allCases, id: \.self) { action in
                let seen = model.answers.signals.filter { $0.action == action }
                GridRow {
                    Text(names[action]!)
                    Text("\(seen.count) of \(LabModel.signalsWanted)")
                    Text(seen.isEmpty ? "" : "\(seen.count { $0.announcedAfter != nil }) of \(seen.count)")
                }
                .monospacedDigit()
            }
        }
        if model.isDone(.signals) { Text("That is enough. Choose Next.") }
        Button("Start this check again") { model.answers.signals = [] }
            .disabled(model.answers.signals.isEmpty)
    }
}

private struct TimingPage: View {
    @Bindable var model: LabModel

    var body: some View {
        Text("LRCLIB has two timings for each of these songs. Play a song in Spotify, switch between A and B, and decide which one follows the singing.")
        if let output = model.output, output.kind != .builtIn {
            Text("Sound is going to \(output.name). Use the built-in speakers for this check, because headphones may add a delay.")
                .bold()
        }

        Picker("Song", selection: Binding { model.song.id } set: { id in
            model.song = TestSong.all.first { $0.id == id } ?? model.song
        }) {
            ForEach(TestSong.all) { song in
                Text(model.answers.timing[song.id]?.verdict == nil ? song.id : "\(song.id) (answered)").tag(song.id)
            }
        }
        .fixedSize()

        switch model.songLyrics[model.song.id] {
        case nil, .loading:
            Text("Getting the lyrics from LRCLIB.")
        case .failed(let reason):
            Text(reason)
            Button("Try again") { model.loadSong() }
        case .ready(let record):
            song(record)
        }
    }

    @ViewBuilder private func song(_ record: LyricsRecord) -> some View {
        if model.song.matches(model.monitor.track) {
            let length = Double(model.monitor.track?.durationMS ?? 0) / 1000
            if abs(length - record.duration) > 2 {
                Text("This version is \(minutes(length)) long and the lyrics are for \(minutes(record.duration)). Try another version of the song.")
                    .bold()
            }
            Picker("Timing", selection: $model.showsTimingA) {
                Text("Timing A").tag(true)
                Text("Timing B").tag(false)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text("First line: A at \(first(a: true)), B at \(first(a: false)). Listen to a few lines, and also somewhere in the middle.")
                .monospacedDigit()

            if model.song.otherRecordID != nil {
                Text("These two are less than half a second apart. A line should appear just before it is sung, never after.")
            }
            Text("Which one is right?")
            HStack {
                verdict("A", .a)
                verdict("B", .b)
                verdict("Both are fine", .both)
                verdict("Neither", .neither)
            }
            if let answer = model.answers.timing[model.song.id]?.verdict {
                Text("Your answer: \(describe(answer)). Now play the next song.")
            }
        } else {
            Text("Play \"\(model.song.title)\" by \(model.song.artist) in Spotify (\(model.song.hint)).")
        }
    }

    private func first(a: Bool) -> String {
        guard let start = model.timing(a: a)?.lines.first?.start else { return "?" }
        return String(format: "%.1f s", locale: .current, start)
    }

    private func verdict(_ title: String, _ verdict: Answers.TimingAnswer.Verdict) -> some View {
        Button(title) { model.judge(verdict) }
    }
}

private func describe(_ verdict: Answers.TimingAnswer.Verdict) -> String {
    switch verdict {
    case .a: "A is right"
    case .b: "B is right"
    case .both: "both are fine"
    case .neither: "neither is right"
    }
}

private struct FullScreenPage: View {
    @Bindable var model: LabModel

    var body: some View {
        Text("The shelf should stay on the desktop and out of full-screen apps. With the planned setting it was visible over Safari, so here are three others to try.")
        Text("1. Make Safari full screen with Control-Command-F, and leave it that way.")
        Text("2. Come back here with Control-Left Arrow, or swipe with three fingers.")
        Text("3. Select a setting, go to Safari, look at the top middle for 3 seconds, come back, and answer.")
        Picker("Setting", selection: Binding { model.stage.fullScreenSetting } set: { model.stage.fullScreenSetting = $0 }) {
            Text("Choose one").tag(FullScreenSetting.planned)
            ForEach(Array(Self.tries.enumerated()), id: \.element) { index, setting in
                Text("Setting \(index + 1)").tag(setting)
            }
        }
        .pickerStyle(.segmented)
        .fixedSize()
        if let index = Self.tries.firstIndex(of: model.stage.fullScreenSetting) {
            YesNo(question: "Setting \(index + 1): was the shelf visible over Safari?", answer: answer(Self.tries[index]))
        }
        Text("Answered: \(model.answers.fullScreenTries?.count ?? 0) of \(Self.tries.count)")
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }

    private static let tries: [FullScreenSetting] = [.fullScreenNone, .lowerLevel, .followMenuBar]

    private func answer(_ setting: FullScreenSetting) -> Binding<Bool?> {
        Binding {
            model.answers.fullScreenTries?[setting.rawValue]
        } set: {
            model.answers.fullScreenTries = (model.answers.fullScreenTries ?? [:]).merging([setting.rawValue: $0].compactMapValues(\.self)) { $1 }
        }
    }
}

private struct HeadphonesPage: View {
    var model: LabModel
    @State private var keys: Any?

    var body: some View {
        Text("This finds out whether Spotify already allows for the delay of your headphones.")
        Text("1. With the built-in speakers, play a song with a clear beat. Pick a starting place you can find again.")
        Text("2. Click Start tapping, then press the space bar on ten beats in a row.")
        Text("3. Switch the sound to your headphones, go back to the same place in the same song, and tap again.")
        Text("Tap with what you hear. Two rounds on each output give a better answer. Repeat step 3 for every pair you use.")

        if let output = model.output {
            Text("Sound goes to \(output.name). macOS reports a delay of \(milliseconds(output.reportedDelayMS / 1000)).")
        } else {
            Text("No sound output was found.")
        }

        if let taps = model.taps {
            HStack {
                Text("Space bar on every beat: \(taps.count) of \(LabModel.tapsPerRound)").font(.title3).monospacedDigit()
                Button("Cancel") { model.cancelTaps() }.keyboardShortcut(.cancelAction)
            }
        } else {
            Button("Start tapping") { model.startTaps() }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canTap)
            if !model.canTap { Text("Start a song in Spotify first.").foregroundStyle(.secondary) }
        }

        rounds
            .onAppear(perform: listenForTaps)
            .onDisappear {
                if let keys { NSEvent.removeMonitor(keys) }
                keys = nil
            }
    }

    @ViewBuilder private var rounds: some View {
        if model.answers.taps.isEmpty {
            Text("No rounds yet.").foregroundStyle(.secondary)
        } else {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 6) {
                ForEach(model.answers.taps) { round in
                    GridRow {
                        Text(round.output.name)
                        Text("from \(minutes(round.positions.first ?? 0))")
                        Button("Remove") { model.removeTaps(round) }
                    }
                }
            }
            .monospacedDigit()
        }
        ForEach(model.tapResults) { result in
            Text(sentence(result))
        }
    }

    private func sentence(_ result: LabModel.TapResult) -> String {
        guard let analysis = result.analysis else {
            return "\(result.output.name): the rounds do not fit together. Tap on every beat, at the same speed in each round."
        }
        return """
        \(result.output.name): your taps came \(milliseconds(analysis.delay)) later than on the speakers, \
        give or take \(milliseconds(2 * analysis.uncertainty)). macOS says to expect \(milliseconds(result.reported)).
        """
    }

    /// Takes the space bar only while a round is running, so that it still works for buttons.
    private func listenForTaps() {
        guard keys == nil else { return }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard model.taps != nil, event.charactersIgnoringModifiers == " " else { return event }
            if !event.isARepeat { model.tap(at: event.timestamp) }
            return nil
        }
    }
}

private struct RebuildsPage: View {
    @Bindable var model: LabModel

    var body: some View {
        Text("macOS should remember the Spotify permission when the app is built again. Claude rebuilds it three times and opens it each time.")
        Text("Rebuilds that found the permission in place: \(model.rebuildsWithPermission) of 3")
            .monospacedDigit()
        if model.rebuildsWithPermission >= 3 {
            YesNo(question: "Did the Spotify dialog appear again?", answer: $model.answers.sawDialogAfterRebuild)
        } else {
            Text("Nothing to do here yet.").foregroundStyle(.secondary)
        }
    }
}

private struct ResultsPage: View {
    var model: LabModel

    var body: some View {
        let open = Check.allCases.filter { $0 != .results && !model.isDone($0) }
        if open.isEmpty {
            Text("Everything is answered. You can go back to the chat.")
        } else {
            Text("Still open: \(open.map(\.title).formatted(.list(type: .and))).")
        }

        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 8) {
            if let look = model.answers.look { row("Look", look.name) }
            ForEach(TestSong.all) { song in
                if let answer = model.answers.timing[song.id], let verdict = answer.verdict {
                    row(song.id, "\(describe(verdict)) (A was the \(answer.aIsWords ? song.timingNames.0 : song.timingNames.1))")
                }
            }
            if let visible = model.answers.shelfInFullScreen { row("Full screen", visible ? "shelf was visible" : "shelf stayed away") }
            ForEach(model.tapResults) { result in
                if let analysis = result.analysis { row(result.output.name, "\(milliseconds(analysis.delay)) later than the speakers") }
            }
        }
        Button("Show the log in Finder") { NSWorkspace.shared.activateFileViewerSelecting([LabFiles.log]) }
    }

    private func row(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(value)
        }
    }
}

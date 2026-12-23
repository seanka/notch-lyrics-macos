import AppKit
import LyricsCore
import ServiceManagement
import SwiftUI

/// Opens the settings window, and lets go of it when it closes. SwiftUI goes on updating a window that is closed but
/// still there. That once cost more processor time than everything else in the app together.
final class SettingsPresenter: NSObject, NSWindowDelegate {
    private let engine: Engine
    private let login: LoginItem
    private(set) var window: NSWindow?

    init(engine: Engine, login: LoginItem = LoginItem()) {
        self.engine = engine
        self.login = login
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        // When the app has just been opened, macOS may leave the previous app in front, and the window would open behind
        // it. So it stays above the others until the user turns to it.
        if !window.isKeyWindow { window.level = .floating }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        window.orderFrontRegardless()
    }

    /// Three pages with icons on top, as in other apps.
    func makeWindow() -> NSWindow {
        let pages = NSTabViewController()
        pages.tabStyle = .toolbar
        for page in SettingsPage.allCases {
            let content = NSHostingController(rootView: SettingsView(page: page, engine: engine, login: LoginSwitch(login)))
            // The window follows the size of the page.
            content.sizingOptions = .preferredContentSize
            // The window takes its title from the page.
            content.title = "Notch Lyrics"
            let item = NSTabViewItem(viewController: content)
            item.label = page.rawValue
            item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: nil)
            pages.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: pages)
        window.toolbarStyle = .preference
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        // It has no size yet, and would end up under the notch.
        if let page = pages.tabViewItems.first?.viewController { window.setContentSize(page.view.fittingSize) }
        window.center()
        self.window = window
        return window
    }

    func windowDidBecomeKey(_ notification: Notification) {
        window?.level = .normal
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = window else { return }
        window = nil
        // Not before everybody else has heard of it: a shortcut that is being recorded has to end first.
        Task {
            closing.delegate = nil
            closing.contentViewController = nil
        }
    }
}

enum SettingsPage: String, CaseIterable {
    /// What has to be settled the first time comes first.
    case general = "General"
    case lyrics = "Lyrics"
    case privacy = "Privacy"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .lyrics: "text.quote"
        case .privacy: "hand.raised"
        }
    }
}

/// Everything the user chooses.
struct SettingsView: View {
    var page: SettingsPage
    var engine: Engine
    @State var login: LoginSwitch
    @State private var recorder = ShortcutRecorder()
    @State private var isAsking = false
    @State private var saved = (songs: 0, corrections: 0)

    var body: some View {
        Form {
            switch page {
            case .general: general
            case .lyrics: lyrics
            case .privacy: privacy
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The second text of a label is drawn small and grey, as in System Settings.
    @ViewBuilder private func label(_ title: String, _ note: String?) -> some View {
        Text(title)
        if let note { Text(note) }
    }

    private func toggle(_ title: String, _ note: String?, _ isOn: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding { isOn } set: { set($0) }) { label(title, note) }
    }

    private func warning(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.red)
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        Section("Notch") {
            toggle("Show lyrics at the notch",
                   engine.hasNotch ? "First turn off any other app that draws there. While this switch is off, no song is looked up."
                                   : "No screen with a notch is in use.",
                   engine.drawsAtNotch, engine.setDrawsAtNotch)
                .disabled(!engine.hasNotch)
        }
        Section("Spotify") { spotify }
        Section("Shortcut") { shortcut }
        Section {
            openAtLogin
        } footer: {
            Text("Notch Lyrics \(AppVersion.number) (\(AppVersion.build))")
                .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                .frame(maxWidth: .infinity).padding(.top, 8)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
    }

    @ViewBuilder private var openAtLogin: some View {
        if login.state == .needsApproval {
            LabeledContent("Open at login") {
                Button("Allow in System Settings…") { SMAppService.openSystemSettingsLoginItems() }
            }
        } else {
            toggle("Open at login", login.state == .notInstalled ? "Only for the copy in Applications." : nil, login.state == .on, login.turn)
                .disabled(login.state == .notInstalled)
        }
        if let problem = login.problem { warning(problem) }
    }

    // MARK: Lyrics

    @ViewBuilder private var lyrics: some View {
        Section("Look") {
            Picker(selection: Binding { engine.textSize } set: { engine.setTextSize($0) }) {
                ForEach(Preferences.TextSize.allCases) { Text("\($0.rawValue) pt").tag($0) }
            } label: {
                label("Text size", "Larger text splits more lines in two.")
            }
            .pickerStyle(.segmented)
            toggle("Highlight words as they are sung", "Only for songs that have a time for every word.",
                   engine.highlightsWords, engine.setHighlightsWords)
            toggle("Show song title and artist", "Above the lyrics, and on its own while nothing is sung.",
                   engine.showsTitle, engine.setShowsTitle)
        }
        Section("Timing") { sound }
    }

    // MARK: Privacy

    @ViewBuilder private var privacy: some View {
        Section("Online") {
            toggle("Look up new songs online",
                   "LRCLIB, a free lyrics service, gets the title, artist, album and length of each new song. Saved songs work without it.",
                   engine.looksUpOnline, engine.setLooksUpOnline)
        }
        Section("Saved lyrics") {
            LabeledContent {
                Button("Clear…") { Task { await clear() } }.disabled(saved.songs == 0 && saved.corrections == 0)
            } label: {
                label("\(saved.songs) song\(saved.songs == 1 ? "" : "s")", "They are a list of what you have played, and stay on this Mac.")
            }
            .task { saved = await engine.savedCounts() }
        }
        Section("Event log") {
            toggle("Keep an event log on this Mac",
                   "For finding faults. It has times and record numbers, but no titles and no lyrics. The app deletes it after 14 days.",
                   engine.log.writesByItself, engine.setSavesLog)
            if engine.log.writesByItself, engine.log.problem != nil { warning("The event log cannot be saved right now.") }
        }
    }

    private func clear() async {
        saved = await engine.savedCounts()
        let alert = Self.clearQuestion(songs: saved.songs, corrections: saved.corrections)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try await engine.clearSavedLyrics(corrections: alert.suppressionButton?.state == .on)
        } catch {
            NSAlert(error: error).runModal()
        }
        saved = await engine.savedCounts()
    }

    static func clearQuestion(songs: Int, corrections: Int) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Delete the saved lyrics of \(songs) song\(songs == 1 ? "" : "s")?"
        alert.informativeText = "They are a list of what you have played. Each song is looked up again the next time it plays. The event log also holds the numbers of these lyrics, and the app deletes its files after 14 days."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        if corrections > 0 {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Also delete my corrections for \(corrections) song\(corrections == 1 ? "" : "s")"
        }
        return alert
    }

    // MARK: Rows

    @ViewBuilder private var spotify: some View {
        switch engine.contact {
        case .answering, .silent:
            LabeledContent("Reading what is playing", value: "Allowed")
        case .closed:
            LabeledContent("Reading what is playing", value: "Open Spotify first")
        case .waiting, .notAskedYet:
            LabeledContent {
                Button("Allow…") {
                    isAsking = true
                    Task {
                        await engine.askForPermission()
                        isAsking = false
                    }
                }
                .disabled(isAsking)
            } label: {
                label("Reading what is playing",
                      "macOS will ask whether Notch Lyrics may control Spotify. It only reads the song and the position, and never changes playback.")
            }
        case .denied:
            LabeledContent {
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
            } label: {
                label("Reading what is playing", "It is turned off. In System Settings, turn on Spotify under Notch Lyrics.")
            }
        }
    }

    @ViewBuilder private var shortcut: some View {
        LabeledContent {
            HStack {
                Button(recorder.isRecording ? "Press the keys" : engine.shortcut?.label ?? "Choose…") {
                    recorder.isRecording ? recorder.stop() : recorder.start(engine)
                }
                if engine.shortcut != nil, !recorder.isRecording {
                    Button("Remove") { engine.setShortcut(nil) }
                }
            }
        } label: {
            label("Show or hide lyrics", "Works in every app. Hold Control or Option and press a key. Escape cancels.")
        }
        if engine.shortcutIsTaken { warning("macOS or another app already uses that one. Try another.") }
    }

    @ViewBuilder private var sound: some View {
        LabeledContent {
            HStack {
                Text(delayText(engine.delay)).monospacedDigit()
                Button("Earlier") { engine.moveLyrics(by: -TimingStep.now) }
                    .disabled(engine.delay <= -TimingStep.farthestOnOutput)
                    .buttonRepeatBehavior(.enabled)
                Button("Later") { engine.moveLyrics(by: TimingStep.now) }
                    .disabled(engine.delay >= TimingStep.farthestOnOutput)
                    .buttonRepeatBehavior(.enabled)
                Button("Reset") { engine.resetDelay() }.disabled(engine.delay == 0)
            }
        } label: {
            label(engine.output?.name ?? "No sound output",
                  "Lines should appear just before they are sung. If they come too early on your headphones, press Later. Hold Option for small steps. Every output keeps its own setting.")
        }
        .disabled(engine.output == nil)
    }
}

/// Waits for the user to press the keys of a new shortcut.
@Observable
final class ShortcutRecorder {
    private(set) var isRecording = false
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var closing: (any NSObjectProtocol)?
    @ObservationIgnored private weak var engine: Engine?

    func start(_ engine: Engine) {
        self.engine = engine
        isRecording = true
        engine.pauseShortcut(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.take(event)
            return nil
        }
        // Closing the window ends the recording, or the present shortcut would stay switched off.
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let closing { NotificationCenter.default.removeObserver(closing) }
        closing = nil
        isRecording = false
        engine?.pauseShortcut(false)
    }

    private func take(_ event: NSEvent) {
        if event.keyCode == 53 { return stop() }  // Escape
        guard let shortcut = Shortcut(event: event) else { return NSSound.beep() }
        stop()
        engine?.setShortcut(shortcut)
    }
}

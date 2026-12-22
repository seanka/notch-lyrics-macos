import AppKit
import LyricsCore
import SwiftUI

/// Everything the user chooses, in the order in which it is needed the first time.
struct SettingsView: View {
    var engine: Engine
    @State private var recorder = ShortcutRecorder()
    @State private var isAsking = false

    var body: some View {
        Form {
            Section("Notch") {
                Toggle("Show lyrics at the notch", isOn: Binding { engine.drawsAtNotch } set: { engine.setDrawsAtNotch($0) })
                    .disabled(!engine.hasNotch)
                Text(engine.hasNotch
                     ? "Dynamic Lyrics draws in the same place. Turn off its island before you turn this on."
                     : "No screen with a notch is in use.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Spotify") { spotify }
            Section("Text size") {
                Picker("Size of the current line", selection: Binding { engine.textSize } set: { engine.setTextSize($0) }) {
                    ForEach(Preferences.TextSize.allCases) { Text("\($0.rawValue) pt").tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Larger text makes the shelf taller and splits more lines in two.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Shortcut") { shortcut }
            Section("Sound") { sound }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var spotify: some View {
        switch engine.contact {
        case .answering, .silent:
            LabeledContent("Reading what is playing", value: "Allowed")
        case .closed:
            LabeledContent("Reading what is playing", value: "Open Spotify first")
        case .waiting, .notAskedYet:
            LabeledContent("Reading what is playing") {
                Button("Allow…") {
                    isAsking = true
                    Task {
                        await engine.askForPermission()
                        isAsking = false
                    }
                }
                .disabled(isAsking)
            }
            Text("macOS will ask whether Notch Lyrics may control Spotify. It only reads the song and the position, and never changes playback.")
                .font(.callout).foregroundStyle(.secondary)
        case .denied:
            LabeledContent("Reading what is playing") {
                Button("Open System Settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
            }
            Text("It is turned off. In System Settings, turn on Spotify under Notch Lyrics.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var shortcut: some View {
        LabeledContent("Show or hide lyrics") {
            HStack {
                Button(recorder.isRecording ? "Press the keys" : engine.shortcut?.label ?? "Choose…") {
                    recorder.isRecording ? recorder.stop() : recorder.start(engine)
                }
                if engine.shortcut != nil, !recorder.isRecording {
                    Button("Remove") { engine.setShortcut(nil) }
                }
            }
        }
        if engine.shortcutIsTaken {
            Text("macOS or another app already uses that one. Try another.").font(.callout).foregroundStyle(.red)
        } else {
            Text("Works in every app. Hold Control, Option or Command and press a key. Escape cancels.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var sound: some View {
        LabeledContent(engine.output?.name ?? "No sound output") {
            HStack {
                Text(delayText(engine.state.delay)).monospacedDigit()
                Button("Earlier") { engine.moveLyrics(by: -Engine.delayStep) }
                Button("Later") { engine.moveLyrics(by: Engine.delayStep) }
                Button("Reset") { engine.resetDelay() }.disabled(engine.state.delay == 0)
            }
        }
        .disabled(engine.output == nil)
        Text("Lines should appear just before they are sung. If they come too early on your headphones, press Later. Every output keeps its own setting.")
            .font(.callout).foregroundStyle(.secondary)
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

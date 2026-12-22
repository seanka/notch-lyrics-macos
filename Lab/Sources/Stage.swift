import AppKit
import LyricsCore
import SwiftUI

/// Ways of keeping the shelf out of full-screen apps.
nonisolated enum FullScreenSetting: String, CaseIterable, Codable, Identifiable, Sendable {
    /// The settings in PLAN.md: every desktop, and no `fullScreenAuxiliary`.
    case planned
    /// Also tell macOS that this window does not belong with full-screen windows.
    case fullScreenNone
    /// Just above the menu bar and not three levels above it. Full-screen apps may cover that level.
    case lowerLevel
    /// Take the shelf away ourselves whenever the menu bar is not on screen.
    case followMenuBar

    var id: Self { self }
}

/// Owns the window under the notch and decides what it shows: nothing, placeholder lines, or a song.
@Observable
final class Stage {
    enum Scene: Equatable {
        case empty, placeholders, song
    }

    /// Invented lines of different lengths. The last one is too long for the shelf at full size.
    static let placeholders = [
        "Paper boats along the copper river",
        "Seven little lamps",
        "Nobody asked the window for its name",
        "Quiet, now",
        "The harbour keeps a chair for every evening train",
    ]

    let shelf: ShelfModel?
    private(set) var scene = Scene.empty
    var changesPlaceholders = true {
        didSet { if scene == .placeholders { playPlaceholders() } }
    }

    private let monitor: PlaybackMonitor
    private let log: EventLog
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var script: Task<Void, Never>?
    @ObservationIgnored private var lyrics: SyncedLyrics?
    @ObservationIgnored private var shownLine: Int?
    @ObservationIgnored private var lateness: [Double] = []
    @ObservationIgnored private var placeholder = 0

    /// Lines appear slightly early, because reading takes a moment.
    private static let lead = 0.15
    private static let opensBefore = 0.6

    init(monitor: PlaybackMonitor, log: EventLog) {
        self.monitor = monitor
        self.log = log
        shelf = NotchGeometry.current().map(ShelfModel.init)
        if let geometry = shelf?.geometry {
            log.add("notch", ["width": geometry.notch.width, "height": geometry.notch.height, "centre": geometry.centre])
        }
    }

    // MARK: Window

    /// Creates the window on first use, so nothing is drawn at the notch before the user has cleared it.
    private func openPanel() {
        guard let shelf else { return }
        if panel == nil {
            let panel = NSPanel(contentRect: shelf.geometry.windowFrame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.ignoresMouseEvents = true
            panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
            // Leaves out `fullScreenAuxiliary`, which should keep it out of full-screen apps. One of the checks.
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: ShelfView(model: shelf))
            panel.setFrame(shelf.geometry.windowFrame, display: true)
            self.panel = panel
        }
        panel?.orderFrontRegardless()
    }

    /// Whether macOS itself lists our window among those on screen right now.
    var isOnScreen: Bool {
        guard let number = panel?.windowNumber,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return windows.contains { $0[kCGWindowNumber as String] as? Int == number }
    }

    var fullScreenSetting = FullScreenSetting.planned {
        didSet { applyFullScreenSetting() }
    }

    private func applyFullScreenSetting() {
        guard let panel else { return }
        let menuBar = Int(CGWindowLevelForKey(.mainMenuWindow))
        panel.level = NSWindow.Level(menuBar + (fullScreenSetting == .lowerLevel ? 1 : 3))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if fullScreenSetting == .fullScreenNone { panel.collectionBehavior.insert(.fullScreenNone) }
        // macOS decides where a window belongs when it is shown.
        panel.orderOut(nil)
        panel.orderFrontRegardless()
        followMenuBar()
    }

    /// The menu bar is a window of its own, so its absence from the screen gives away a full-screen app.
    var menuBarIsOnScreen: Bool {
        windowsAtTheTop().contains { $0.layer == Int(CGWindowLevelForKey(.mainMenuWindow)) && $0.frame.minY == 0 }
    }

    func followMenuBar() {
        guard fullScreenSetting == .followMenuBar, scene != .empty, let panel else { return }
        let wanted = menuBarIsOnScreen
        if wanted, !panel.isVisible { panel.orderFrontRegardless() }
        if !wanted, panel.isVisible { panel.orderOut(nil) }
    }

    /// Wide windows that touch the menu bar area. Owner, layer and frame can be read without any permission.
    func windowsAtTheTop() -> [(owner: String, layer: Int, frame: CGRect)] {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.compactMap { window in
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds), frame.minY < 39, frame.width >= 1000 else { return nil }
            return (window[kCGWindowOwnerName as String] as? String ?? "?", window[kCGWindowLayer as String] as? Int ?? 0, frame)
        }
    }

    var isReportedVisible: Bool { panel?.occlusionState.contains(.visible) ?? false }

    // MARK: Scenes

    func clear() {
        script?.cancel()
        scene = .empty
        lyrics = nil
        shelf?.isOpen = false
    }

    func showPlaceholders() {
        guard scene != .placeholders else { return }
        openPanel()
        scene = .placeholders
        lyrics = nil
        playPlaceholders()
    }

    func setLook(_ look: Look) {
        shelf?.look = look
        if scene == .placeholders { shelf?.fitWidth(to: Self.placeholders) }
    }

    func nextPlaceholder() {
        placeholder = (placeholder + 1) % Self.placeholders.count
        showPlaceholder()
    }

    private func showPlaceholder() {
        shelf?.show(Self.placeholders[placeholder], next: Self.placeholders[(placeholder + 1) % Self.placeholders.count])
    }

    func toggleShelf() {
        shelf?.isOpen.toggle()
    }

    private func playPlaceholders() {
        script?.cancel()
        shelf?.fitWidth(to: Self.placeholders)
        showPlaceholder()
        shelf?.isOpen = true
        guard changesPlaceholders else { return }
        script = Task {
            while await pause(3) {
                nextPlaceholder()
                // Once per round, close and open again, because that movement is part of the look.
                if placeholder == 0 {
                    shelf?.isOpen = false
                    guard await pause(1.5) else { return }
                    shelf?.isOpen = true
                }
            }
        }
    }

    /// Follows `lyrics` on the playback clock until told otherwise.
    func follow(_ lyrics: SyncedLyrics) {
        openPanel()
        scene = .song
        self.lyrics = lyrics
        shelf?.fitWidth(to: lyrics.lines.map(\.text))
        followClock(jumped: true)
    }

    /// Works out the current line from the clock, then sleeps until the next change. Never counts lines.
    func followClock(jumped: Bool) {
        guard scene == .song, let lyrics, let shelf else { return }
        script?.cancel()
        if jumped { shownLine = nil }

        script = Task {
            var due: Double?
            while !Task.isCancelled {
                let now = PlaybackMonitor.now
                guard let position = monitor.clock.position(at: now) else {
                    shelf.isOpen = false
                    return
                }
                let index = lyrics.lineIndex(at: position + Self.lead)
                if let index {
                    if index != shownLine {
                        // Slide only from one line to the one after it. Anything else is a jump.
                        shelf.show(lyrics.lines[index].text, next: text(index + 1, in: lyrics),
                                   fading: index == (shownLine ?? -1) + 1)
                        shownLine = index
                        if let due { noteLateness(now - due) }
                    }
                    shelf.isOpen = true
                } else {
                    let first = lyrics.lines.first?.start ?? .infinity
                    shelf.show("", next: text(0, in: lyrics), fading: false)
                    shelf.isOpen = position >= first - Self.opensBefore
                }

                let next = nextChange(after: index, position: position, in: lyrics)
                guard let next, let time = monitor.clock.time(ofPosition: next) else { return }
                due = time
                guard await pause(max(time - PlaybackMonitor.now, 0.001)) else { return }
            }
        }
    }

    private func text(_ index: Int, in lyrics: SyncedLyrics) -> String {
        lyrics.lines.indices.contains(index) ? lyrics.lines[index].text : ""
    }

    private func nextChange(after index: Int?, position: Double, in lyrics: SyncedLyrics) -> Double? {
        let next = (index ?? -1) + 1
        guard next < lyrics.lines.count else { return nil }
        let start = lyrics.lines[next].start
        if index == nil, position < start - Self.opensBefore { return start - Self.opensBefore }
        return start - Self.lead
    }

    private func noteLateness(_ seconds: Double) {
        lateness.append(seconds * 1000)
        guard lateness.count >= 10 else { return }
        let sorted = lateness.sorted()
        log.add("line changes", ["count": sorted.count, "lateMS50": log.rounded(sorted[sorted.count / 2]),
                                 "lateMSMax": log.rounded(sorted.last!)])
        lateness = []
    }

    /// False if the task was cancelled meanwhile. macOS may delay an ordinary timer by over 100 ms, so allow no slack.
    private func pause(_ seconds: Double) async -> Bool {
        (try? await Task.sleep(for: .seconds(seconds), tolerance: .zero)) != nil
    }
}

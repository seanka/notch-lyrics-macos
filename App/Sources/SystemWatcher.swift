import AppKit
import LyricsCore

/// Notices when nobody can be looking at the screen, and when the screen itself changes.
final class SystemWatcher {
    var awayChanged: (Bool) -> Void = { _ in }
    var screensChanged: () -> Void = {}
    /// The user went to another desktop, or in or out of a full-screen app.
    var spaceChanged: () -> Void = {}
    /// Reduce Motion or Increase Contrast was turned on or off.
    var displayOptionsChanged: () -> Void = {}

    /// Where macOS announces things. Tests pass centers of their own: a pretended lock would otherwise reach every
    /// other app on this Mac.
    struct Centers {
        var workspace = NSWorkspace.shared.notificationCenter
        var everywhere: NotificationCenter = DistributedNotificationCenter.default()
        var app = NotificationCenter.default
    }

    private let centers: Centers
    private let isLocked: @MainActor () -> Bool
    private var presence = Presence() {
        didSet { if presence.isAway != oldValue.isAway { awayChanged(presence.isAway) } }
    }

    init(centers: Centers = Centers(), isLocked: @escaping @MainActor () -> Bool = screenIsLocked) {
        self.centers = centers
        self.isLocked = isLocked
    }

    func start() {
        let news: [(NotificationCenter, Notification.Name, Presence.Event)] = [
            (centers.workspace, NSWorkspace.willSleepNotification, .willSleep),
            (centers.workspace, NSWorkspace.didWakeNotification, .didWake),
            (centers.workspace, NSWorkspace.screensDidSleepNotification, .screenOff),
            (centers.workspace, NSWorkspace.screensDidWakeNotification, .screenOn),
            (centers.workspace, NSWorkspace.sessionDidResignActiveNotification, .otherUser),
            (centers.workspace, NSWorkspace.sessionDidBecomeActiveNotification, .thisUser),
            (centers.everywhere, .init("com.apple.screenIsLocked"), .locked),
            (centers.everywhere, .init("com.apple.screenIsUnlocked"), .unlocked),
        ]
        for (center, name, event) in news {
            observe(center, name) { $0.take(event) }
        }
        // Later changes are announced, but not that the screen was locked already.
        if isLocked() { presence.handle(.locked) }
        observe(centers.workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.spaceChanged() }
        observe(centers.workspace, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) { $0.displayOptionsChanged() }
        observe(centers.app, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
    }

    private func take(_ event: Presence.Event) {
        var new = presence
        new.handle(event)
        if [.didWake, .screenOn, .thisUser].contains(event), !isLocked() { new.isNotLocked() }
        presence = new
    }

    private static func screenIsLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool == true
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (SystemWatcher) -> Void) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
    }
}

import AppKit

/// Notices when nobody can be looking at the screen: asleep, locked, or switched to another user.
final class SystemWatcher {
    var awayChanged: (Bool) -> Void = { _ in }
    var screensChanged: () -> Void = {}
    /// The user went to another desktop, or in or out of a full-screen app.
    var spaceChanged: () -> Void = {}

    private var reasons: Set<String> = [] {
        didSet { if reasons.isEmpty != oldValue.isEmpty { awayChanged(!reasons.isEmpty) } }
    }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        let pairs: [(NotificationCenter, Notification.Name, Notification.Name, String)] = [
            (workspace, NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "asleep"),
            (workspace, NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "screen off"),
            (workspace, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "other user"),
            (DistributedNotificationCenter.default(), .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), "locked"),
        ]
        for (center, begins, ends, reason) in pairs {
            observe(center, begins) { $0.reasons.insert(reason) }
            observe(center, ends) { $0.reasons.remove(reason) }
        }
        // Later changes are announced, but not that the screen was locked already.
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if session?["CGSSessionScreenIsLocked"] as? Bool == true { reasons.insert("locked") }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.spaceChanged() }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (SystemWatcher) -> Void) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
    }
}

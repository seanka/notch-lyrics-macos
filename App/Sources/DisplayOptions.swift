import AppKit

/// What the user has asked of every app, under Accessibility in System Settings.
nonisolated struct DisplayOptions: Equatable {
    /// Nothing slides, grows or springs. Everything fades.
    var reducesMotion = false
    var increasesContrast = false

    @MainActor static var current: DisplayOptions {
        DisplayOptions(reducesMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                       increasesContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
    }
}

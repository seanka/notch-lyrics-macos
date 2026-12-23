import Foundation

/// What the user has chosen, kept between launches.
enum Preferences {
    enum TextSize: Int, CaseIterable, Identifiable {
        case small = 14, medium = 16, large = 18
        var id: Int { rawValue }
        var points: Double { Double(rawValue) }
    }

    private static var store: UserDefaults { .standard }

    /// Nothing is drawn at the notch before the user has cleared it of other apps.
    static var drawsAtNotch: Bool {
        get { store.bool(forKey: "drawsAtNotch") }
        set { store.set(newValue, forKey: "drawsAtNotch") }
    }

    static var looksUpOnline: Bool {
        get { store.object(forKey: "looksUpOnline") as? Bool ?? true }
        set { store.set(newValue, forKey: "looksUpOnline") }
    }

    /// Whether the event log is written to a file by itself.
    static var savesLog: Bool {
        get { store.object(forKey: "savesLog") as? Bool ?? true }
        set { store.set(newValue, forKey: "savesLog") }
    }

    /// Whether words light up as they are sung.
    static var highlightsWords: Bool {
        get { store.bool(forKey: "highlightsWords") }
        set { store.set(newValue, forKey: "highlightsWords") }
    }

    /// Whether the title and the artist are shown above the lyrics, and in breaks on their own.
    static var showsTitle: Bool {
        get { store.bool(forKey: "showsTitle") }
        set { store.set(newValue, forKey: "showsTitle") }
    }

    static var textSize: TextSize {
        get { TextSize(rawValue: store.integer(forKey: "textSize")) ?? .small }
        set { store.set(newValue.rawValue, forKey: "textSize") }
    }

    static var shortcut: Shortcut? {
        get { store.data(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } }
        set { store.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "shortcut") }
    }

    /// Seconds by which lyrics appear later on one sound output. Negative means earlier.
    static func delay(for outputID: String) -> Double {
        (store.dictionary(forKey: "delays")?[outputID] as? Double) ?? 0
    }

    static func setDelay(_ seconds: Double, for outputID: String) {
        var delays = store.dictionary(forKey: "delays") ?? [:]
        delays[outputID] = seconds == 0 ? nil : seconds
        store.set(delays, forKey: "delays")
    }
}

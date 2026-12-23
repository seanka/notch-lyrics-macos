import Foundation

/// What happened during a week of use, from the app's event logs.
public struct WeekSummary: Sendable {
    /// A time in which the shelf was closed for one reason.
    public struct Hidden: Equatable, Sendable {
        public var start: Date
        public var end: Date
        public var reason: String
        /// Seconds of music meanwhile.
        public var music = 0.0

        public var length: Double { end.timeIntervalSince(start) }
    }

    public struct Run: Equatable, Sendable {
        public var start: Date
        /// The last thing in the log. If the app vanished, that happened some time after this.
        public var end: Date
        public var version: String?
        public var ending: Ending
    }

    public enum Ending: Equatable, Sendable {
        case quit
        /// The Mac was shut down or restarted, or the user logged out.
        case quitByMac
        case logTurnedOff
        /// A crash, a forced quit, or a Mac that lost power or restarted without asking the app.
        case vanished(macRestarted: Bool)
        /// The newest run. It is still going, or it vanished and nobody has opened the app since.
        case open
        /// Versions before 0.4 wrote nothing when they quit.
        case notRecorded
    }

    /// Shorter ones are over before anybody could look.
    private static let worthALook = 5.0

    public private(set) var runs: [Run] = []
    /// Every period in which the shelf was closed, the oldest first.
    public private(set) var hidden: [Hidden] = []
    /// How often Spotify did not answer, by the number macOS gave.
    public private(set) var failedReadings: [Int: Int] = [:]
    public private(set) var failedLookups = 0
    public private(set) var failedSaves = 0
    public private(set) var lineChanges = 0
    public private(set) var lateChanges = 0
    public private(set) var latestMS = 0.0
    /// Visits to full-screen apps, and how many of them macOS listed the shelf in.
    public private(set) var fullScreenVisits = 0
    public private(set) var shelfInFullScreen = 0
    public private(set) var movements = MovementCount()

    public var vanished: [Run] {
        runs.filter { if case .vanished = $0.ending { true } else { false } }
    }

    public init(_ logs: EventLogs) {
        for (number, entries) in logs.runs.enumerated() {
            guard let start = entries.lazy.compactMap(\.date).first, let end = entries.last(where: { $0.date != nil })?.date else { continue }
            let next = number + 1 < logs.runs.count ? logs.runs[number + 1] : nil
            runs.append(Run(start: start, end: end, version: entries.lazy.compactMap(\.version).first, ending: Self.ending(of: entries, before: next)))
            movements.add(entries)
            count(entries)
            hidden += Self.hidden(in: entries)
        }
    }

    private static func ending(of run: [LogEntry], before next: [LogEntry]?) -> Ending {
        // Saving a copy by hand is not an ending.
        let last = run.last { $0.event != "saved" }
        if last?.event == "quit" { return last?.byMac == true ? .quitByMac : .quit }
        if last?.event == "log off" { return .logTurnedOff }
        guard let boot = run.lazy.compactMap(\.boot).first else { return .notRecorded }
        guard let next else { return .open }
        return .vanished(macRestarted: next.lazy.compactMap(\.boot).first.map { $0 != boot } ?? false)
    }

    private mutating func count(_ entries: [LogEntry]) {
        for entry in entries {
            switch entry.event {
            case "reading failed": failedReadings[entry.code ?? 0, default: 0] += 1
            case "lookup failed": failedLookups += 1
            case "saving failed", "log not written": failedSaves += 1
            case "line changes":
                lineChanges += entry.count ?? 0
                lateChanges += entry.over20ms ?? 0
                latestMS = max(latestMS, entry.latestMS ?? 0)
            case "space" where entry.dockListed == false:
                fullScreenVisits += 1
                if entry.shelfListed == true { shelfInFullScreen += 1 }
            default: break
            }
        }
    }

    private static func hidden(in entries: [LogEntry]) -> [Hidden] {
        var all: [Hidden] = []
        var present: Hidden?
        var isPlaying = false
        var before: Double?
        for entry in entries {
            // Counted while the Mac is awake, but the period itself goes on during sleep.
            if let before, isPlaying { present?.music += max(entry.seconds - before, 0) }
            before = entry.seconds
            if let date = entry.date { present?.end = date }
            if entry.event == "music" { isPlaying = entry.playing ?? isPlaying }
            guard entry.event == "shelf", let isOpen = entry.open, let date = entry.date else { continue }
            if let present { all.append(present) }
            present = isOpen ? nil : Hidden(start: date, end: date, reason: entry.reason ?? "unknown")
        }
        if let present { all.append(present) }
        return all
    }

    /// Periods worth checking against what you remember: while music played, each reason in turn, the newest first.
    /// Long breaks in the singing are left out, because they are part of every song and nobody remembers them.
    public func toCheck(_ most: Int = 10) -> [Hidden] {
        let worth = hidden.filter { $0.music >= Self.worthALook && $0.reason != "long break" }
        var waiting = Dictionary(grouping: worth, by: \.reason).mapValues { $0.sorted { $0.start < $1.start } }
        var chosen: [Hidden] = []
        while chosen.count < most, !waiting.isEmpty {
            for reason in waiting.keys.sorted() where chosen.count < most {
                if let newest = waiting[reason]?.popLast() { chosen.append(newest) } else { waiting[reason] = nil }
            }
        }
        return chosen.sorted { $0.start > $1.start }
    }
}

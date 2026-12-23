import Foundation

/// Recent events, kept in memory and written to a file only when the user asks.
///
/// Never give it lyric text, song titles or artists.
final class EventLog {
    private struct Entry {
        var date: Date
        var seconds: Double
        var event: String
        var details: [String: Any]
    }

    static let folder = URL.applicationSupportDirectory.appending(path: "NotchLyrics/logs")
    private static let mostEntries = 50_000

    private var entries: [Entry] = []

    func add(_ event: String, _ details: [String: Any] = [:]) {
        entries.append(Entry(date: .now, seconds: ProcessInfo.processInfo.systemUptime, event: event, details: details))
        if entries.count > Self.mostEntries { entries.removeFirst(Self.mostEntries / 10) }
    }

    /// Writes one line of JSON per event and returns the new file.
    func save(to folder: URL = folder) throws -> URL {
        // Tells how long the last state lasted.
        add("saved")
        var data = Data()
        for entry in entries {
            var line = entry.details
            line["event"] = entry.event
            line["date"] = entry.date.ISO8601Format(.iso8601(timeZone: .current, includingFractionalSeconds: true))
            line["seconds"] = Self.rounded(entry.seconds)
            data += try JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes])
            data += Data("\n".utf8)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .init(identifier: .gregorian)))
        let file = folder.appending(path: "events-\(name).jsonl")
        try data.write(to: file, options: .atomic)
        return file
    }

    /// Four decimals. As a decimal number, because JSON would write 0.1 as 0.10000000000000001.
    static func rounded(_ value: Double) -> NSNumber {
        NSDecimalNumber(string: String(format: "%.4f", value))
    }
}

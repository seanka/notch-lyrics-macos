import Foundation
import LyricsCore

// Counts how often the music opened or closed the shelf, from saved event logs.
//
//   swift run LogCheck events-*.jsonl
//
// The app writes a log when you choose "Save Event Log". It holds no titles and no lyrics.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

/// The first line of a log. The same one again means that both logs come from the same run of the app.
struct Start: Decodable, Hashable {
    var date: String
}

let files = CommandLine.arguments.dropFirst()
if files.isEmpty { fail("Which logs? For example: LogCheck events-2026-12-23-181500.jsonl") }

var runs: [Start: [MovementCount.Entry]] = [:]
for file in files {
    guard let data = FileManager.default.contents(atPath: file) else { fail("Cannot read \(file)") }
    let lines = data.split(separator: UInt8(ascii: "\n"))
    do {
        guard let start = try lines.first.map({ try JSONDecoder().decode(Start.self, from: $0) }) else { continue }
        let entries = try lines.map { try JSONDecoder().decode(MovementCount.Entry.self, from: $0) }
        // A later log of the same run holds the earlier one.
        if entries.count > runs[start]?.count ?? 0 { runs[start] = entries }
    } catch {
        fail("\(file) is not an event log")
    }
}

var count = MovementCount()
for entries in runs.values { count.add(entries) }

let hours = count.listened / 3600
print("Runs of the app:       \(runs.count)")
print("Music heard:           \(hours.formatted(.number.precision(.fractionLength(2)))) hours")
print("Moved by the music:    \(count.byMusic) times (\(count.openings) openings, \(count.closings) closings)")
print("Moved by anything else: \(count.others) times (pausing, skipping, hiding, calls, locking)")
guard let perHour = count.perHour else { fail("No music in these logs") }
print("Per hour of music:     \(Int(perHour.rounded()))")
if hours < 2 {
    print("Too early to judge: the plan asks for at least 2 hours.")
} else {
    print(perHour > 120 ? "More than 120 an hour: the closing rules need work." : "At most 120 an hour, as planned. About 80 was expected.")
}

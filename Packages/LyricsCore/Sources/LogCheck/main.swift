import Foundation
import LyricsCore

// Sums up a week of use from the app's event logs.
//
//   swift run LogCheck                   reads the app's own folder
//   swift run LogCheck events-*.jsonl    reads these files, or every log in a folder
//   Add --all to list every period in which the lyrics were hidden.
//
// The logs hold no titles and no lyrics.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

func logs(at path: String) -> [String] {
    var isFolder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { fail("There is nothing at \(path)") }
    guard isFolder.boolValue else { return [path] }
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { fail("Cannot read \(path)") }
    return names.filter { $0.hasSuffix(".jsonl") }.sorted().map { "\(path)/\($0)" }
}

func time(_ date: Date) -> String {
    date.formatted(.verbatim("\(weekday: .abbreviated) \(day: .defaultDigits) \(month: .abbreviated) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
                             locale: Locale(identifier: "en"), timeZone: .current, calendar: .init(identifier: .gregorian)))
}

func length(_ seconds: Double) -> String {
    let whole = Int(seconds.rounded())
    if whole < 60 { return "\(whole) s" }
    if whole < 3600 { return "\(whole / 60) min \(whole % 60) s" }
    return "\(whole / 3600) h \(whole % 3600 / 60) min"
}

func words(_ reason: String) -> String {
    let known = [
        "long break": "long break in the singing", "lookingUp": "looking for lyrics", "instrumental": "instrumental",
        "notSynced": "only lyrics without times", "notFound": "no lyrics found", "lookupFailed": "lyrics service not reached",
        "lookupsOff": "online lookup is off", "hiddenForSong": "hidden by you for this song", "hiddenByUser": "hidden by you",
        "microphone": "microphone in use", "away": "asleep or locked", "paused": "paused", "nothingPlaying": "nothing playing",
        "positionUnknown": "finding the place in the song", "spotifyClosed": "Spotify closed", "spotifySilent": "Spotify did not answer",
        "waitingForSpotify": "waiting for Spotify", "permissionNotAsked": "permission not given yet", "permissionDenied": "permission refused",
        "notASong(advert)": "advert", "notASong(podcast)": "podcast", "notASong(localFile)": "local file",
    ]
    return known[reason] ?? reason
}

func line(_ hidden: WeekSummary.Hidden) -> String {
    let music = hidden.music >= 1 ? ", with \(length(hidden.music)) of music" : ""
    return "  \(time(hidden.start))  \(words(hidden.reason)), \(length(hidden.length))\(music)"
}

var arguments = Array(CommandLine.arguments.dropFirst())
let listsAll = arguments.contains("--all")
arguments.removeAll { $0 == "--all" }
if arguments.isEmpty { arguments = [URL.applicationSupportDirectory.appending(path: "NotchLyrics/logs").path(percentEncoded: false)] }

let files = arguments.flatMap(logs).map { path in
    guard let data = FileManager.default.contents(atPath: path) else { fail("Cannot read \(path)") }
    return data
}
let read = EventLogs(files)
let week = WeekSummary(read)
guard let first = week.runs.first, let last = week.runs.last else { fail("No event logs there") }

print("From \(time(first.start)) to \(time(week.runs.map(\.end).max() ?? last.end))\n")

print("Runs of the app: \(week.runs.count)")
for run in week.runs {
    let ending = switch run.ending {
    case .quit: "you quit it"
    case .quitByMac: "the Mac shut down, restarted or logged out"
    case .logTurnedOff: "saving the log was turned off"
    case .vanished(false): "ENDED WITHOUT QUITTING: a crash or a forced quit, some time after this"
    case .vanished(true): "ENDED WITHOUT QUITTING, and the Mac restarted: a crash or no power, some time after this"
    case .open: "still open, or ended since without a trace"
    case .notRecorded: "this version did not note how it ended"
    }
    print("  \(time(run.start)) to \(time(run.end))  \(ending)")
}
print("Ended without quitting: \(week.vanished.count)")
if read.unreadable > 0 { print("Lines that cannot be read: \(read.unreadable). A crash while writing leaves one.") }

print("\nHidden, by reason:")
for (reason, periods) in Dictionary(grouping: week.hidden, by: \.reason).sorted(by: { ($1.value.count, $0.key) < ($0.value.count, $1.key) }) {
    let total = periods.map(\.length).reduce(0, +), longest = periods.map(\.length).max() ?? 0
    print("  \(periods.count) times  \(words(reason)): \(length(total)) in total, \(length(longest)) at most")
}
if listsAll {
    print("\nEvery hidden period:")
    week.hidden.forEach { print(line($0)) }
} else {
    let toCheck = week.toCheck()
    if !toCheck.isEmpty {
        print("\nDo you remember these? Lyrics were hidden while music played:")
        toCheck.forEach { print(line($0)) }
    }
    print("Add --all to see all \(week.hidden.count) periods.")
}

let failed = week.failedReadings.values.reduce(0, +)
let codes = week.failedReadings.sorted { $0.key < $1.key }.map { "code \($0.key): \($0.value)" }.joined(separator: ", ")
print("\nFailed readings of Spotify: \(failed)\(failed > 0 ? " (\(codes))" : "")")
print("Lyrics service not reached: \(week.failedLookups) times")
if week.failedSaves > 0 { print("Could not save something:  \(week.failedSaves) times") }
print("Line changes:              \(week.lineChanges), \(week.lateChanges) of them more than 20 ms late, the latest by \(Int(week.latestMS.rounded(.up))) ms")
if week.fullScreenVisits > 0 {
    print("Full-screen apps:          visited \(week.fullScreenVisits) times, and macOS listed the shelf there \(week.shelfInFullScreen) times")
}

let count = week.movements
print("\nMusic heard:           \((count.listened / 3600).formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en")))) hours")
print("Moved by the music:    \(count.byMusic) times (\(count.openings) openings, \(count.closings) closings)")
print("Moved by anything else: \(count.others) times (pausing, skipping, hiding, calls, locking)")
if let perHour = count.perHour {
    print("Per hour of music:     \(Int(perHour.rounded()))")
    if count.listened < 7200 {
        print("Too early to judge: the plan asks for at least 2 hours.")
    } else {
        print(perHour > 120 ? "More than 120 an hour: the closing rules need work." : "At most 120 an hour, as planned. About 80 was expected.")
    }
}

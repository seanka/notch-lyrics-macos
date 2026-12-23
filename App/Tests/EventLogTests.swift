import AppKit
import LyricsCore
import Testing

struct EventLogTests {
    private let folder = URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)/logs")

    private func log(after seconds: Double = 0.05, writes: Bool = true) -> EventLog {
        EventLog(folder: folder, writesByItself: writes, writesAfter: seconds)
    }

    private func written() -> [Data] { LogFiles.own(in: folder).compactMap { try? Data(contentsOf: $0) } }
    private func events() -> [String] { EventLogs(written()).runs.flatMap(\.self).map(\.event) }

    private func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<400 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    @Test func eventsReachTheFileByThemselves() async {
        let log = log()
        log.add("a")
        log.add("b", ["code": -600])
        #expect(await wait { events() == ["a", "b"] })
        log.add("c")
        #expect(await wait { events() == ["a", "b", "c"] })
        let runs = EventLogs(written()).runs
        #expect(runs.count == 1)
        #expect(runs.first?.dropFirst().first?.code == -600)
        #expect(runs.first?.first?.date.map { abs($0.timeIntervalSinceNow) < 10 } == true)
    }

    @Test func nothingIsWrittenUnlessWanted() async {
        let log = log(writes: false)
        log.add("a")
        log.write(waits: true)
        #expect(!FileManager.default.fileExists(atPath: folder.path()))

        log.setWritesByItself(true)
        log.add("b")
        log.setWritesByItself(false)
        log.add("c")
        log.write(waits: true)
        try? await Task.sleep(for: .milliseconds(200))
        // Not "a" either: it happened while the user did not want it.
        #expect(events() == ["log on", "b", "log off"])
    }

    @Test func quittingWaitsForTheFile() {
        let log = log(after: 60)
        log.add("a")
        log.write(waits: true)
        #expect(events() == ["a"])
    }

    @Test func aCrashInTheMiddleOfALineCostsOnlyThatLine() throws {
        let first = log(after: 60)
        first.add("a")
        first.write(waits: true)
        let file = try #require(LogFiles.own(in: folder).first)
        try (Data(contentsOf: file) + Data(#"{"event":"half a li"#.utf8)).write(to: file)
        let second = log(after: 60)
        second.add("b")
        second.write(waits: true)
        let logs = EventLogs(written())
        #expect(logs.runs.map { $0.map(\.event) } == [["a"], ["b"]])
        #expect(logs.unreadable == 1)
    }

    @Test func aFolderThatCannotBeWrittenLosesNothing() async throws {
        // A file where the folder should be.
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: folder)
        let log = log()
        log.add("a")
        #expect(await wait { log.problem != nil })
        try FileManager.default.removeItem(at: folder)
        #expect(await wait { log.problem == nil && events() == ["a", "log not written"] })
    }

    @Test func aFullDayGetsMoreFilesAndTheOldestGo() {
        let limits = LogFiles.Limits(days: 14, fileBytes: 100, allBytes: 250)
        let line = Data((String(repeating: "x", count: 59) + "\n").utf8)
        for _ in 0..<12 { #expect(LogFiles.append(line, to: folder, at: .now, limits: limits) == nil) }
        let files = LogFiles.own(in: folder)
        // Sixty bytes each, so one line fits in a file and four files in the folder.
        #expect(files.count == 4)
        #expect(files.last!.lastPathComponent.hasSuffix("-12.jsonl"))
    }

    @Test func onlyItsOwnOldFilesAreDeleted() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = ["auto-2026-01-01-01.jsonl", "auto-2026-01-20-01.jsonl", "events-2026-01-01-101500.jsonl", "auto-notes.jsonl", "auto-2026-01-01-01.txt"]
        for name in names { try Data("x".utf8).write(to: folder.appending(path: name)) }
        #expect(LogFiles.own(in: folder).map(\.lastPathComponent) == ["auto-2026-01-01-01.jsonl", "auto-2026-01-20-01.jsonl"])
        LogFiles.clean(folder, at: try Date("2026-01-22T09:00:00Z", strategy: .iso8601))
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path())
        #expect(Set(left) == Set(names.dropFirst()))
    }

    /// The whole way: the app's engine writes, and the summary understands it.
    @Test func theSummaryReadsWhatTheEngineWrites() async throws {
        let stage = Stage()
        #expect(await stage.open())
        stage.engine.toggleHidden()
        try? await Task.sleep(for: .milliseconds(300))
        stage.engine.toggleHidden()
        stage.engine.stop(byMac: false)

        let files = LogFiles.own(in: stage.folder.appending(path: "logs")).compactMap { try? Data(contentsOf: $0) }
        let text = files.map { String(decoding: $0, as: UTF8.self) }.joined()
        for secret in ["Quiet Lamp", "Boats", "paper boat"] { #expect(!text.contains(secret)) }

        let logs = EventLogs(files)
        #expect(logs.unreadable == 0)
        let week = WeekSummary(logs)
        #expect(week.runs.map(\.ending) == [.quit])
        // Times in the log are cut to whole milliseconds.
        let byUser = week.hidden.filter { $0.reason == "hiddenByUser" }
        #expect(byUser.count == 1 && byUser[0].length >= 0.29 && byUser[0].music >= 0.29)
        #expect(week.lineChanges > 0 || week.hidden.contains { $0.reason == "lookingUp" })
    }
}

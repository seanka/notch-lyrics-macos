import Foundation
import Testing
@testable import LyricsCore

struct WeekSummaryTests {
    private static let noon = Date(timeIntervalSince1970: 1_800_000_000)

    /// One line of a log. `at` counts seconds from noon, and `seconds` the same unless the Mac slept.
    private func line(_ event: String, at time: Double, run: String? = "a", awake: Double? = nil, _ more: String = "") -> String {
        let name = run.map { #","run":"\#($0)""# } ?? ""
        return #"{"event":"\#(event)","date":"\#(LogEntry.text(Self.noon + time))","seconds":\#(awake ?? time)\#(name)\#(more.isEmpty ? "" : "," + more)}"#
    }

    private func start(at time: Double, run: String, boot: String = "x") -> String {
        line("start", at: time, run: run, #""version":"0.4","boot":"\#(boot)""#)
    }

    private func shelf(_ open: Bool, _ reason: String, at time: Double, awake: Double? = nil) -> String {
        line("shelf", at: time, awake: awake, #""open":\#(open),"reason":"\#(reason)""#)
    }

    private func logs(_ files: [String]...) -> EventLogs {
        EventLogs(files.map { Data(($0.joined(separator: "\n") + "\n").utf8) })
    }

    // MARK: Files

    @Test func aRunOverSeveralFilesIsOneRun() {
        let first = [start(at: 0, run: "a"), line("song", at: 10)], second = [line("song", at: 90_000), start(at: 90_100, run: "b")]
        for logs in [logs(first, second), logs(second, first)] {
            #expect(logs.runs.map { $0.map(\.seconds) } == [[0, 10, 90_000], [90_100]])
        }
    }

    @Test func runsThatStartTogetherKeepTheirOrder() {
        let names = (0..<20).map { "run\($0)" }
        #expect(logs(names.map { start(at: 0, run: $0) }).runs.map { $0[0].run } == names)
    }

    @Test func aSavedCopyCountsNothingTwice() {
        let own = [start(at: 0, run: "a"), line("song", at: 10), line("saved", at: 20), line("song", at: 30)]
        #expect(logs(own, Array(own.prefix(3))).runs.map(\.count) == [4])
    }

    @Test func olderVersionsAreToldApartByTheirFirstLine() {
        let run = [line("start", at: 0, run: nil), line("song", at: 5, run: nil), line("saved", at: 9, run: nil)]
        let other = [line("start", at: 50, run: nil), line("song", at: 55, run: nil)]
        #expect(logs(run, Array(run.prefix(2)), other).runs.map(\.count) == [3, 2])
        #expect(WeekSummary(logs(run, other)).runs.map(\.ending) == [.notRecorded, .notRecorded])
    }

    @Test func aBrokenLineIsSkippedAndCounted() {
        let logs = logs([start(at: 0, run: "a"), #"{"event":"son"#, line("song", at: 10)])
        #expect(logs.runs.map(\.count) == [2])
        #expect(logs.unreadable == 1)
    }

    @Test func datesOfOlderVersionsHaveNoZone() throws {
        let old = try #require(LogEntry.date("2026-12-23T10:44:34.123"))
        #expect(LogEntry.date(LogEntry.text(old)) == old)
        #expect(Calendar.current.dateComponents([.hour, .minute], from: old) == DateComponents(hour: 10, minute: 44))
    }

    // MARK: Endings

    private func endings(_ lines: [String]...) -> [WeekSummary.Ending] {
        WeekSummary(EventLogs(lines.map { Data($0.joined(separator: "\n").utf8) })).runs.map(\.ending)
    }

    @Test func aRunSaysHowItEnded() {
        let next = [start(at: 100, run: "b")]
        #expect(endings([start(at: 0, run: "a"), line("quit", at: 9, #""byMac":false"#)], next) == [.quit, .open])
        #expect(endings([start(at: 0, run: "a"), line("quit", at: 9, #""byMac":true"#)], next) == [.quitByMac, .open])
        #expect(endings([start(at: 0, run: "a"), line("log off", at: 9)], next) == [.logTurnedOff, .open])
        #expect(endings([start(at: 0, run: "a"), line("quit", at: 9), line("saved", at: 10)], next) == [.quit, .open])
    }

    @Test func aRunWithoutAnEndingVanished() {
        #expect(endings([start(at: 0, run: "a"), line("song", at: 9)], [start(at: 100, run: "b")]) == [.vanished(macRestarted: false), .open])
        #expect(endings([start(at: 0, run: "a")], [start(at: 100, run: "b", boot: "y")]) == [.vanished(macRestarted: true), .open])
        // Turned off and on again, and then it crashed.
        #expect(endings([start(at: 0, run: "a"), line("log off", at: 5), line("log on", at: 9)], [start(at: 100, run: "b")])
                == [.vanished(macRestarted: false), .open])
    }

    // MARK: Hidden

    @Test func everyHiddenPeriodHasItsReasonLengthAndMusic() {
        let week = WeekSummary(logs([
            start(at: 0, run: "a"), shelf(false, "lookingUp", at: 0), line("music", at: 0, #""playing":true"#), shelf(true, "line", at: 2),
            shelf(false, "microphone", at: 100), shelf(true, "line", at: 160),
            shelf(false, "paused", at: 200), line("music", at: 203, #""playing":false"#),
            // Asleep for an hour, which the other clock does not count.
            shelf(false, "away", at: 210), shelf(true, "line", at: 3820, awake: 220),
            shelf(false, "notFound", at: 3830, awake: 230), line("quit", at: 3840, awake: 240),
        ]))
        #expect(week.hidden.map(\.reason) == ["lookingUp", "microphone", "paused", "away", "notFound"])
        #expect(week.hidden.map(\.length) == [2, 60, 10, 3610, 10])
        #expect(week.hidden.map(\.music) == [2, 60, 3, 0, 0])
        #expect(week.toCheck().map(\.reason) == ["microphone"])
    }

    @Test func whatToCheckCoversEveryReasonTheNewestFirst() {
        var lines = [start(at: 0, run: "a"), line("music", at: 0, #""playing":true"#)]
        for number in 0..<20 { lines += [shelf(false, "notFound", at: Double(number) * 100), shelf(true, "line", at: Double(number) * 100 + 50)] }
        lines += [shelf(false, "microphone", at: 2000), shelf(true, "line", at: 2010), shelf(false, "microphone", at: 2100), shelf(true, "line", at: 2110)]
        lines += [shelf(false, "long break", at: 2200), shelf(true, "line", at: 2220)]
        let chosen = WeekSummary(logs(lines)).toCheck()
        #expect(chosen.count == 10)
        #expect(chosen.count { $0.reason == "microphone" } == 2)
        #expect(chosen.filter { $0.reason == "notFound" }.map { $0.start.timeIntervalSince(Self.noon) } == [1900, 1800, 1700, 1600, 1500, 1400, 1300, 1200])
    }

    // MARK: Numbers

    @Test func faultsAreCounted() {
        let week = WeekSummary(logs([
            start(at: 0, run: "a"), line("reading failed", at: 1, #""code":-600"#), line("reading failed", at: 2, #""code":-600"#),
            line("reading failed", at: 3, #""code":-1712"#), line("lookup failed", at: 4), line("saving failed", at: 5),
            line("line changes", at: 6, #""count":40,"late":3,"over20ms":1,"latestMS":31.5"#),
            line("line changes", at: 7, #""count":2,"late":0,"over20ms":0,"latestMS":0"#),
            line("space", at: 8, #""dockListed":false,"shelfListed":true"#), line("space", at: 9, #""dockListed":false,"shelfListed":false"#),
            line("space", at: 10, #""dockListed":true,"shelfListed":true"#),
        ]))
        #expect(week.failedReadings == [-600: 2, -1712: 1])
        #expect((week.failedLookups, week.failedSaves) == (1, 1))
        #expect((week.lineChanges, week.lateChanges, week.latestMS) == (42, 1, 31.5))
        #expect((week.fullScreenVisits, week.shelfInFullScreen) == (2, 1))
    }

    @Test func movementsOfAllRunsAddUp() {
        func run(_ name: String, at time: Double) -> [String] {
            [line("start", at: time, run: name), line("music", at: time, run: name, #""playing":true"#),
             line("shelf", at: time, run: name, #""open":true,"reason":"line""#),
             line("shelf", at: time + 100, run: name, #""open":false,"reason":"long break""#)]
        }
        let week = WeekSummary(logs(run("a", at: 0), run("b", at: 1000)))
        #expect(week.movements.closings == 2)
        #expect(week.movements.listened == 200)
    }

    @Test func nothingGivesNothing() {
        #expect(WeekSummary(EventLogs([])).runs.isEmpty)
        #expect(WeekSummary(EventLogs([Data()])).hidden.isEmpty)
    }
}

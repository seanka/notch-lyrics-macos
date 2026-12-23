import Foundation
import LyricsCore

/// Notes what the app does. It keeps recent events in memory and adds them to a file about once a minute, so that a
/// crash or a restart of the Mac loses little.
///
/// Never give it lyric text, song titles or artists, or the names of apps other than those using the microphone.
final class EventLog {
    private struct Entry {
        var date: Date
        var seconds: Double
        var event: String
        var details: [String: Any]
    }

    static let defaultFolder = URL.applicationSupportDirectory.appending(path: "NotchLyrics/logs")
    private static let mostEntries = 50_000

    /// Seconds between an event and the moment it is in the file, at most.
    private let writesAfter: Double
    private let folder: URL
    private let run = String(UUID().uuidString.prefix(8))
    private var entries: [Entry] = []

    /// Whether events are added to a file by themselves.
    private(set) var writesByItself: Bool
    /// Why the latest attempt to write failed. Tried again a minute later.
    private(set) var problem: String?
    private var unwritten: [Entry] = []
    private var nextWrite: Task<Void, Never>?
    /// Not the main thread, because a line may be due while the disk is busy.
    private let queue = DispatchQueue(label: "event-log", qos: .utility)

    init(folder: URL = defaultFolder, writesByItself: Bool = Preferences.savesLog, writesAfter: Double = 60) {
        self.folder = folder
        self.writesByItself = writesByItself
        self.writesAfter = writesAfter
        queue.async { [folder] in LogFiles.clean(folder, at: .now) }
    }

    func add(_ event: String, _ details: [String: Any] = [:]) {
        let entry = Entry(date: .now, seconds: ProcessInfo.processInfo.systemUptime, event: event, details: details)
        entries.append(entry)
        if entries.count > Self.mostEntries { entries.removeFirst(Self.mostEntries / 10) }
        guard writesByItself else { return }
        unwritten.append(entry)
        planWrite()
    }

    /// What belongs to every start, so that a log can tell which app wrote it and whether the Mac restarted.
    static var identity: [String: Any] {
        ["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown", "boot": boot]
    }

    /// Turning it off leaves the files that are there. They are deleted when they are old.
    func setWritesByItself(_ writes: Bool) {
        guard writes != writesByItself else { return }
        if writes {
            writesByItself = true
            add("log on", Self.identity)
        } else {
            add("log off")
        }
        write()
        writesByItself = writes
        if !writes { nextWrite?.cancel() }
    }

    // MARK: Writing by itself

    /// Nothing happens while there is nothing to write.
    private func planWrite() {
        guard nextWrite == nil else { return }
        nextWrite = Task {
            try? await Task.sleep(for: .seconds(writesAfter), tolerance: .seconds(writesAfter / 6))
            nextWrite = nil
            if !Task.isCancelled { write() }
        }
    }

    /// Adds what is new to the file. Waits for the disk only when the app is about to end.
    func write(waits: Bool = false) {
        guard writesByItself, !unwritten.isEmpty else {
            if waits { queue.sync {} }
            return
        }
        let new = unwritten
        unwritten = []
        guard let data = try? data(of: new) else { return }
        if waits {
            queue.sync { _ = LogFiles.append(data, to: folder, at: .now) }
        } else {
            queue.async { [folder] in
                let problem = LogFiles.append(data, to: folder, at: .now)
                Task { @MainActor in self.wrote(new, problem) }
            }
        }
    }

    private func wrote(_ new: [Entry], _ problem: String?) {
        let isNews = problem != nil && self.problem == nil
        self.problem = problem
        guard let problem else { return }
        unwritten = new + unwritten
        // A disk that stays full must not fill the memory instead.
        if unwritten.count > Self.mostEntries / 10 { unwritten.removeFirst(unwritten.count - Self.mostEntries / 10) }
        if isNews { add("log not written", ["problem": problem]) } else { planWrite() }
    }

    // MARK: Saving a copy

    /// Writes everything since the app was opened, one line of JSON per event, and returns the new file.
    func save() throws -> URL {
        // Tells how long the last state lasted.
        add("saved")
        write()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .init(identifier: .gregorian)))
        let file = folder.appending(path: "events-\(name).jsonl")
        try data(of: entries).write(to: file, options: .atomic)
        return file
    }

    private func data(of entries: [Entry]) throws -> Data {
        var data = Data()
        for entry in entries {
            var line = entry.details
            line["event"] = entry.event
            line["run"] = run
            line["date"] = LogEntry.text(entry.date)
            line["seconds"] = Self.rounded(entry.seconds)
            data += try JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes])
            data += Data("\n".utf8)
        }
        return data
    }

    /// Four decimals. As a decimal number, because JSON would write 0.1 as 0.10000000000000001.
    static func rounded(_ value: Double) -> NSNumber {
        NSDecimalNumber(string: String(format: "%.4f", value))
    }

    /// Changes with every restart of the Mac, and means nothing else.
    private static let boot: String = {
        var text = [CChar](repeating: 0, count: 64)
        var size = text.count
        guard sysctlbyname("kern.bootsessionuuid", &text, &size, nil, 0) == 0 else { return "unknown" }
        return String(String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self).prefix(8))
    }()
}

/// The files the log writes by itself: one per day, or more if a day is very full.
///
/// It only ever deletes files with its own kind of name. Copies saved by the user are left alone.
nonisolated enum LogFiles {
    struct Limits {
        var days = 14
        var fileBytes = 5_000_000
        var allBytes = 25_000_000
    }

    /// Returns what went wrong, or nil.
    static func append(_ data: Data, to folder: URL, at date: Date, limits: Limits = Limits()) -> String? {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let day = "auto-\(date.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)", timeZone: .current, calendar: .init(identifier: .gregorian))))"
            let today = own(in: folder).filter { $0.lastPathComponent.hasPrefix(day) }
            if let latest = today.last, size(of: latest) + data.count <= limits.fileBytes {
                let file = try FileHandle(forUpdating: latest)
                defer { try? file.close() }
                let end = try file.seekToEnd()
                // A crash in the middle of a line must not spoil the next one.
                if end > 0 {
                    try file.seek(toOffset: end - 1)
                    if try file.read(upToCount: 1) != Data("\n".utf8) { try file.write(contentsOf: Data("\n".utf8)) }
                }
                try file.write(contentsOf: data)
            } else {
                // Not the number of files, because the first ones of a very full day may be gone already.
                let latest = today.last.flatMap { Int($0.deletingPathExtension().lastPathComponent.dropFirst(day.count + 1)) } ?? 0
                try data.write(to: folder.appending(path: "\(day)-\(String(format: "%02d", latest + 1)).jsonl"), options: .withoutOverwriting)
                clean(folder, at: date, limits: limits)
            }
            return nil
        } catch {
            return "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    /// Deletes what is too old, and the oldest if there is too much.
    static func clean(_ folder: URL, at date: Date, limits: Limits = Limits()) {
        let files = own(in: folder)
        var bytes = files.map(size).reduce(0, +)
        for file in files {
            guard age(of: file, at: date) > limits.days || (bytes > limits.allBytes && file != files.last) else { break }
            bytes -= size(of: file)
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// The oldest first. "auto-2026-12-23-01.jsonl" and nothing else.
    static func own(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.filter { $0.wholeMatch(of: /auto-\d{4}-\d{2}-\d{2}-\d{2,}\.jsonl/) != nil }.sorted().map { folder.appending(path: $0) }
    }

    /// Days since the date in the name. The date of the file changes when somebody copies it.
    private static func age(of file: URL, at date: Date) -> Int {
        let written = try? Date(file.lastPathComponent.dropFirst(5).prefix(10) + "T12:00:00Z", strategy: .iso8601)
        return written.map { Int(date.timeIntervalSince($0) / 86_400) } ?? 0
    }

    private static func size(of file: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.size] as? Int) ?? 0
    }
}

import Foundation

/// One line of the event log. Only what is needed to read it again.
public struct LogEntry: Decodable, Equatable, Sendable {
    public var event: String
    /// On a clock that never jumps. It stands still while the Mac sleeps and starts again with every restart.
    public var seconds: Double
    public var date: Date?
    /// The same for everything between one start of the app and the next. Versions before 0.4 do not say.
    public var run: String?
    public var version: String?
    /// The same until the Mac restarts.
    public var boot: String?
    public var open: Bool?
    public var reason: String?
    /// Whether music is playing, in entries called "music".
    public var playing: Bool?
    /// What Spotify announced. The only sign of playback in logs of versions before 0.3.
    public var state: String?
    /// The listener went to this song before the previous one was over. Versions before 0.3 do not say.
    public var skipped: Bool?
    /// Why a reading failed, as the number macOS gave.
    public var code: Int?
    /// How many line changes there were, how many of them came more than 20 ms late, and the latest of them.
    public var count: Int?
    public var over20ms: Int?
    public var latestMS: Double?
    /// After going to another desktop: whether macOS lists the shelf and the Dock as on screen.
    public var shelfListed: Bool?
    public var dockListed: Bool?
    /// The app quit because the Mac was shut down or restarted, or the user logged out.
    public var byMac: Bool?

    public init(_ event: String, at seconds: Double, open: Bool? = nil, reason: String? = nil, playing: Bool? = nil,
                state: String? = nil, skipped: Bool? = nil) {
        (self.event, self.seconds, self.open, self.reason) = (event, seconds, open, reason)
        (self.playing, self.state, self.skipped) = (playing, state, skipped)
    }

    /// How dates are written. Versions before 0.4 left out the time zone and meant the one of this Mac.
    public static func text(_ date: Date) -> String { withZone.format(date) }
    static func date(_ text: String) -> Date? { (try? withZone.parse(text)) ?? (try? withoutZone.parse(text)) }

    private static let withZone = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, includingFractionalSeconds: true, timeZone: .autoupdatingCurrent)
    private static let withoutZone = Date.ISO8601FormatStyle(timeZone: .autoupdatingCurrent).year().month().day()
        .dateTimeSeparator(.standard).time(includingFractionalSeconds: true)

    private enum Key: String, CodingKey {
        case event, seconds, date, run, version, boot, open, reason, playing, state, skipped, code, count, over20ms, latestMS
        case shelfListed, dockListed, byMac
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        event = try values.decode(String.self, forKey: .event)
        seconds = try values.decode(Double.self, forKey: .seconds)
        let written = try values.decodeIfPresent(String.self, forKey: .date)
        date = written.flatMap(Self.date)
        run = try values.decodeIfPresent(String.self, forKey: .run)
        version = try values.decodeIfPresent(String.self, forKey: .version)
        boot = try values.decodeIfPresent(String.self, forKey: .boot)
        open = try values.decodeIfPresent(Bool.self, forKey: .open)
        reason = try values.decodeIfPresent(String.self, forKey: .reason)
        playing = try values.decodeIfPresent(Bool.self, forKey: .playing)
        state = try values.decodeIfPresent(String.self, forKey: .state)
        skipped = try values.decodeIfPresent(Bool.self, forKey: .skipped)
        code = try values.decodeIfPresent(Int.self, forKey: .code)
        count = try values.decodeIfPresent(Int.self, forKey: .count)
        over20ms = try values.decodeIfPresent(Int.self, forKey: .over20ms)
        latestMS = try values.decodeIfPresent(Double.self, forKey: .latestMS)
        shelfListed = try values.decodeIfPresent(Bool.self, forKey: .shelfListed)
        dockListed = try values.decodeIfPresent(Bool.self, forKey: .dockListed)
        byMac = try values.decodeIfPresent(Bool.self, forKey: .byMac)
    }
}

/// Puts the files of a week together again: one run of the app can be spread over several files, and be in a saved copy too.
public struct EventLogs: Sendable {
    /// Everything between one start of the app and the next, the oldest first.
    public private(set) var runs: [[LogEntry]] = []
    /// Lines that make no sense. A crash in the middle of writing leaves one.
    public private(set) var unreadable = 0

    public init(_ files: [Data]) {
        var seen: Set<Data> = []
        var entries: [String: [(place: Int, entry: LogEntry)]] = [:]
        for file in files {
            let lines = file.split(separator: UInt8(ascii: "\n"))
            // Older versions do not name the run, but a later copy of the same run starts with the same line.
            let unnamed = lines.first.map { String(decoding: $0, as: UTF8.self) } ?? ""
            for line in lines where seen.insert(Data(line)).inserted {
                if let entry = try? JSONDecoder().decode(LogEntry.self, from: line) {
                    entries[entry.run ?? unnamed, default: []].append((seen.count, entry))
                } else {
                    unreadable += 1
                }
            }
        }
        runs = entries.values
            .map { run in run.sorted { ($0.entry.seconds, $0.place) < ($1.entry.seconds, $1.place) } }
            .sorted { (Self.start(of: $0.map(\.entry)), $0[0].place) < (Self.start(of: $1.map(\.entry)), $1[0].place) }
            .map { $0.map(\.entry) }
    }

    private static func start(of run: [LogEntry]) -> Date { run.lazy.compactMap(\.date).first ?? .distantPast }
}

import Foundation
import Security

/// Everything the user answered. Saved, so that a rebuild in the middle of the checks loses nothing.
nonisolated struct Answers: Codable, Sendable {
    var look: Look?
    var songs = Array(repeating: "", count: 5)
    var lookNotes = ""
    var sawPermissionDialog: Bool?
    var sawDialogAfterRebuild: Bool?
    var launches: [Launch] = []
    var signals: [Signal] = []
    var timing: [String: TimingAnswer] = [:]
    var shelfInFullScreen: Bool?
    /// Was the shelf visible over a full-screen app? One answer per setting tried after the planned one failed.
    var fullScreenTries: [String: Bool]?
    var showsNextLine: Bool?
    var taps: [TapRound] = []

    struct Launch: Codable, Sendable {
        var build: String
        /// Differs for every build, which proves that a rebuild really made a new program.
        var codeHash: String
        var date: Date
        /// The permission state before this launch asked for anything.
        var permission: Int
    }

    struct Signal: Codable, Sendable {
        enum Action: String, Codable, CaseIterable, Sendable {
            case pause, play, seek
        }

        var action: Action
        /// Seconds from when we saw the change to when Spotify announced it. Nil if it never did.
        var announcedAfter: Double?
    }

    struct TimingAnswer: Codable, Sendable {
        enum Verdict: String, Codable, Sendable {
            case a, b, both, neither
        }

        /// Which timing is called A is decided by chance, so the label gives nothing away.
        var aIsWords: Bool
        var verdict: Verdict?
        var output: String?
    }

    struct TapRound: Codable, Identifiable, Sendable {
        var id = UUID()
        var output: AudioOutput
        var trackID: String
        var positions: [Double]
    }
}

/// The lab's files, all under Application Support and never in the project folder.
nonisolated enum LabFiles {
    static let folder = URL.applicationSupportDirectory.appending(path: "NotchLyricsLab")
    static let answers = folder.appending(path: "answers.json")
    static let log = folder.appending(path: "log.jsonl")
    static let records = folder.appending(path: "records")

    static func loadAnswers() -> Answers {
        guard let data = try? Data(contentsOf: answers) else { return Answers() }
        if let saved = try? JSONDecoder().decode(Answers.self, from: data) { return saved }
        // A newer build could not read them. Set them aside, so that the next save does not overwrite them.
        try? data.write(to: folder.appending(path: "answers-before-\(build).json"))
        return Answers()
    }

    static func save(_ value: Answers) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: answers, options: .atomic)
    }

    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    static let codeHash: String = {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var information: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, [], &information) == errSecSuccess,
              let hash = (information as? [String: Any])?[kSecCodeInfoUnique as String] as? Data else { return "?" }
        return hash.map { String(format: "%02x", $0) }.joined()
    }()
}

/// Appends one line of JSON per event. Never give it lyric text.
final class EventLog {
    private let handle: FileHandle?
    private let started = ProcessInfo.processInfo.systemUptime

    init() {
        try? FileManager.default.createDirectory(at: LabFiles.folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: LabFiles.log.path) {
            FileManager.default.createFile(atPath: LabFiles.log.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: LabFiles.log)
        _ = try? handle?.seekToEnd()
    }

    func add(_ event: String, _ details: [String: Any] = [:]) {
        var line = details
        line["event"] = event
        line["date"] = Date.now.ISO8601Format()
        line["seconds"] = rounded(ProcessInfo.processInfo.systemUptime - started)
        line["build"] = LabFiles.build
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: .sortedKeys) else { return }
        try? handle?.write(contentsOf: data + Data("\n".utf8))
    }

    func rounded(_ value: Double) -> Double {
        (value * 10_000).rounded() / 10_000
    }
}

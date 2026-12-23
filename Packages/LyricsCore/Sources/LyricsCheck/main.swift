import Foundation
import LyricsCore
import LyricsLibrary

// Lists which lyrics are chosen for a list of songs and why, the least certain first. It never prints lyrics.
//
//   swift run LyricsCheck songs.tsv       looks up every song; one per line: title, artist, album, seconds, with tabs between
//   swift run LyricsCheck --saved folder  lists what the app has saved in that folder, without the network
//   Add --all to see every record that was turned down.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

func songs(in file: String) -> [Track] {
    guard let text = try? String(contentsOfFile: file, encoding: .utf8) else { fail("Cannot read \(file)") }
    return text.split(whereSeparator: \.isNewline).enumerated().compactMap { index, line in
        guard !line.hasPrefix("#") else { return nil }
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard fields.count >= 4, let seconds = Double(fields[3]) else { fail("Line \(index + 1) needs a title, an artist, an album and seconds") }
        return Track(id: "check:\(index + 1)", title: fields[0], artist: fields[1], album: fields[2], durationMS: Int(seconds * 1000))
    }
}

/// Only a folder that is deleted at the end is ever written to.
func lookUp(_ tracks: [Track]) async -> [SavedSong] {
    let folder = URL.temporaryDirectory.appending(path: "LyricsCheck/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = LyricsStore(folder: folder)
    var pace = LyricsService.Pace()
    pace.startsAfter = .zero
    let service = LyricsService(store: store, pace: pace)
    var result: [SavedSong] = []
    for track in tracks {
        await service.follow(track.id, details: { track }) { news in
            if case .failed(let error) = news { print("\(track.title): \(error), trying again") }
        }
        if let song = store.song(track.id) { result.append(song) }
    }
    return result
}

func doubt(_ song: SavedSong) -> Int { song.doubts.map(\.weight).reduce(0, +) }

func describe(_ song: SavedSong, withRejected: Bool) -> String {
    var lines = ["\(song.track.title) | \(song.track.artist) | \(song.track.album) | \(Double(song.track.durationMS) / 1000) s"]
    if song.outcome == .found, let record = song.record, let timings = RecordPicker.timings(in: record),
       let version = [timings.main, timings.other].compactMap(\.self).first(where: { $0.source == song.source }) {
        lines.append("  record \(record.id), first line at \(version.lyrics.lines[0].start) s, \(version.lyrics.lines.count) lines")
        lines.append("  why: \(song.reasons.joined(separator: ", "))")
        if !song.doubts.isEmpty { lines.append("  doubts (\(doubt(song))): \(song.doubts.map(\.text).joined(separator: ", "))") }
    } else {
        let what = switch song.outcome {
        case .instrumental: "instrumental, says record \(song.record?.id ?? 0)"
        case .notSynced: "only text without times"
        default: "nothing"
        }
        lines.append("  \(what)")
        if song.outcome != .instrumental { lines.append("  why: \(song.whyNothing)") }
    }
    if withRejected { lines += song.rejected.map { "    not \($0.recordID): \($0.reason)" } }
    return lines.joined(separator: "\n")
}

var arguments = Array(CommandLine.arguments.dropFirst())
let withRejected = arguments.contains("--all")
arguments.removeAll { $0 == "--all" }

let checked: [SavedSong]
if arguments.first == "--saved", arguments.count == 2 {
    checked = LyricsStore(folder: URL(filePath: arguments[1])).allSongs()
} else if arguments.count == 1, !arguments[0].hasPrefix("-") {
    checked = await lookUp(songs(in: arguments[0]))
} else {
    fail("Usage: LyricsCheck [--all] songs.tsv | --saved folder")
}

let found = checked.filter { $0.outcome == .found }
print("\(checked.count) songs: \(found.count) with lyrics, \(checked.count { $0.outcome == .instrumental }) instrumental, "
      + "\(checked.count { $0.outcome == .notSynced }) without times, \(checked.count { $0.outcome == .notFound }) not found\n")
for song in found.sorted(by: { (doubt($1), $0.track.title) < (doubt($0), $1.track.title) }) + checked.filter({ $0.outcome != .found }) {
    print(describe(song, withRejected: withRejected))
}

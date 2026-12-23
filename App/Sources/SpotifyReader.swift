import AppKit
import LyricsCore

nonisolated enum SpotifyFailure: Error, Equatable {
    /// The track changed in the middle of a reading, so its parts may not belong together.
    case trackChanged
    /// macOS or Spotify refused, with the code it gave.
    case refused(Int)

    var kind: PlaybackState.Failure {
        switch self {
        case .refused(-1744): .notAskedYet
        case .refused(-1743): .denied
        default: .noAnswer
        }
    }
}

/// Says what is playing. Spotify, or a stand-in in the tests.
nonisolated protocol MusicPlayer: Sendable {
    func askPermission(_ process: pid_t) async -> Int
    func reading(from process: pid_t) async throws(SpotifyFailure) -> PlaybackReading
    func track(from process: pid_t) async throws(SpotifyFailure) -> Track?
}

/// Asks the running Spotify process what is playing. It only ever reads.
///
/// Every question goes to a process and not to an app name, so it can never relaunch Spotify. An Apple Event
/// blocks its thread until the answer arrives, so this actor has a queue of its own.
actor SpotifyReader: MusicPlayer {
    private let queue = DispatchSerialQueue(label: "spotify-reader", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }
    private var check = SongCheck()
    private var checkedProcess: pid_t?

    /// Shows the macOS permission dialog if the user has not answered it before, and waits for the answer.
    func askPermission(_ process: pid_t) -> Int {
        guard let address = NSAppleEventDescriptor(processIdentifier: process).aeDesc else { return -600 }
        return Int(AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true))
    }

    func reading(from process: pid_t) throws(SpotifyFailure) -> PlaybackReading {
        if process != checkedProcess { (check, checkedProcess) = (SongCheck(), process) }
        let now = { ProcessInfo.processInfo.systemUptime }
        let started = now()

        let outcome = try check.read(
            song: { () throws(SpotifyFailure) in try trackID(process) },
            // State and position have to come from the same moment, so they are read in one event.
            position: { () throws(SpotifyFailure) in try get(property("pALL"), from: process) }, now: now
        )
        switch outcome {
        case .changed: throw .trackChanged
        case .nothingLoaded:
            return PlaybackReading(trackID: "", state: .stopped, position: 0, askedAt: started, answeredAt: now())
        case .fits(let trackID, let player, let askedAt, let answeredAt):
            guard let state = player.forKeyword(code("pPlS")), let position = player.forKeyword(code("pPos")) else {
                throw .refused(0)
            }
            let playerState: PlaybackReading.State = switch state.enumCodeValue {
            case code("kPSP"): .playing
            case code("kPSp"): .paused
            default: .stopped
            }
            return PlaybackReading(trackID: trackID, state: playerState, position: position.doubleValue,
                                   askedAt: askedAt, answeredAt: answeredAt)
        }
    }

    func track(from process: pid_t) throws(SpotifyFailure) -> Track? {
        guard let id = try trackID(process) else { return nil }
        let current = property("pTrk")
        // Spotify refuses to return all track properties in one event.
        let track = Track(
            id: id,
            title: try get(property("pnam", of: current), from: process).stringValue ?? "",
            artist: try get(property("pArt", of: current), from: process).stringValue ?? "",
            album: try get(property("pAlb", of: current), from: process).stringValue ?? "",
            durationMS: Int(try get(property("pDur", of: current), from: process).int32Value)
        )
        guard try trackID(process) == id else { throw .trackChanged }
        return track
    }

    // MARK: Apple Events

    private func trackID(_ process: pid_t) throws(SpotifyFailure) -> String? {
        do {
            return try get(property("ID  ", of: property("pTrk")), from: process).stringValue
        } catch .refused(-1728) {
            return nil  // "No such object": nothing is loaded.
        }
    }

    private func get(_ object: NSAppleEventDescriptor,
                     from process: pid_t) throws(SpotifyFailure) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code("getd"),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: process),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object, forKeyword: keyDirectObject)

        // Without this flag, an ordinary reading could bring up the permission dialog.
        let doNotPrompt = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract, doNotPrompt], timeout: 1)
        } catch {
            throw .refused((error as NSError).code)
        }
        if let error = reply.paramDescriptor(forKeyword: keyErrorNumber), error.int32Value != 0 {
            throw .refused(Int(error.int32Value))
        }
        guard let result = reply.paramDescriptor(forKeyword: keyDirectObject) else { throw .refused(0) }
        return result
    }

    private func property(_ name: String, of container: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        let specifier = NSAppleEventDescriptor.record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: AEKeyword(keyAEDesiredClass))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: AEKeyword(keyAEKeyForm))
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code(name)), forKeyword: AEKeyword(keyAEKeyData))
        specifier.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        return specifier.coerce(toDescriptorType: typeObjectSpecifier)!
    }

    /// Four-letter codes, as listed in Spotify's scripting dictionary.
    private func code(_ letters: String) -> FourCharCode {
        letters.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}

import AppKit
import LyricsCore

nonisolated struct SpotifyTrack: Equatable, Sendable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var durationMS: Int
}

nonisolated enum SpotifyFailure: Error, Equatable {
    case notRunning
    /// macOS has not asked the user yet.
    case notAskedYet
    case denied
    /// The track changed in the middle of a reading, so its parts may not belong together.
    case trackChanged
    case other(Int)

    init(code: Int) {
        self = switch code {
        case -600, -609: .notRunning
        case -1744: .notAskedYet
        case -1743: .denied
        default: .other(code)
        }
    }
}

/// Asks the running Spotify process what is playing. It only ever reads.
///
/// An Apple Event blocks its thread until the answer arrives, so this actor has a queue of its own.
actor SpotifyReader {
    static let bundleID = "com.spotify.client"

    private let queue = DispatchSerialQueue(label: "spotify-reader", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// The permission state as macOS reports it: 0 allowed, -1744 not asked yet, -1743 denied, -600 not running.
    /// With `asking`, macOS may show its dialog, and this waits until the user has answered.
    func permission(asking: Bool) -> Int {
        guard let target = try? spotify(), let address = target.aeDesc else { return -600 }
        return Int(AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking))
    }

    func reading() throws(SpotifyFailure) -> PlaybackReading {
        let target = try spotify()
        guard let before = try trackID(target) else { return stopped() }

        // State and position have to come from the same moment, so they are read in one event.
        let askedAt = ProcessInfo.processInfo.systemUptime
        let player = try get(property("pALL"), from: target)
        let answeredAt = ProcessInfo.processInfo.systemUptime

        guard try trackID(target) == before else { throw .trackChanged }
        guard let state = player.forKeyword(code("pPlS")), let position = player.forKeyword(code("pPos")) else {
            throw .other(0)
        }
        let playerState: PlaybackReading.State = switch state.enumCodeValue {
        case code("kPSP"): .playing
        case code("kPSp"): .paused
        default: .stopped
        }
        return PlaybackReading(trackID: before, state: playerState, position: position.doubleValue,
                               askedAt: askedAt, answeredAt: answeredAt)
    }

    func track() throws(SpotifyFailure) -> SpotifyTrack? {
        let target = try spotify()
        guard let id = try trackID(target) else { return nil }
        let current = property("pTrk")
        // Spotify refuses to return all track properties in one event.
        let track = SpotifyTrack(
            id: id,
            title: try get(property("pnam", of: current), from: target).stringValue ?? "",
            artist: try get(property("pArt", of: current), from: target).stringValue ?? "",
            album: try get(property("pAlb", of: current), from: target).stringValue ?? "",
            durationMS: Int(try get(property("pDur", of: current), from: target).int32Value)
        )
        guard try trackID(target) == id else { throw .trackChanged }
        return track
    }

    // MARK: Apple Events

    /// Addressing the process and not the app name means a reading can never relaunch Spotify.
    private func spotify() throws(SpotifyFailure) -> NSAppleEventDescriptor {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first else {
            throw .notRunning
        }
        return NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
    }

    private func stopped() -> PlaybackReading {
        let now = ProcessInfo.processInfo.systemUptime
        return PlaybackReading(trackID: "", state: .stopped, position: 0, askedAt: now, answeredAt: now)
    }

    private func trackID(_ target: NSAppleEventDescriptor) throws(SpotifyFailure) -> String? {
        do {
            return try get(property("ID  ", of: property("pTrk")), from: target).stringValue
        } catch .other(-1728) {
            return nil  // "No such object": nothing is loaded.
        }
    }

    private func get(_ object: NSAppleEventDescriptor,
                     from target: NSAppleEventDescriptor) throws(SpotifyFailure) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: code("core"), eventID: code("getd"), targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(object, forKeyword: keyDirectObject)

        // Without this flag, an ordinary reading could bring up the permission dialog.
        let doNotPrompt = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract, doNotPrompt], timeout: 1)
        } catch {
            throw SpotifyFailure(code: (error as NSError).code)
        }
        if let error = reply.paramDescriptor(forKeyword: keyErrorNumber), error.int32Value != 0 {
            throw SpotifyFailure(code: Int(error.int32Value))
        }
        guard let result = reply.paramDescriptor(forKeyword: keyDirectObject) else { throw .other(0) }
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

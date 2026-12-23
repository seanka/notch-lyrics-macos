import CoreAudio
import Foundation

nonisolated struct SoundOutput: Equatable, Sendable {
    /// Stays the same when a pair of headphones disconnects and comes back.
    var id: String
    var name: String
    /// What macOS says the output adds. Only noted in the log.
    var reportedDelayMS: Double
}

nonisolated struct SoundNews: Equatable, Sendable {
    var output: SoundOutput?
    /// Apps that are listening to a microphone, any microphone.
    var listeners: [String]
}

/// Checks which output plays the sound, and whether any app uses a microphone. Asked once a second.
///
/// It asks the apps whether they are recording. Asking the microphone instead would miss every microphone but the
/// default one, and headsets that count as in use when they only play music.
///
/// Asking every app each time took as much processor time as reading Spotify. So most of the time it asks only those
/// that use sound at all. macOS announces when that changes, but not when an app starts to record. That was tried.
actor SoundWatcher {
    /// In case an announcement is missed, every app is asked after this many seconds.
    private static let asksAllAfter = 5.0

    private let queue = DispatchSerialQueue(label: "sound-watcher", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Every app that macOS lists, and whether it is playing or recording something.
    private var usesSound: [AudioObjectID: Bool] = [:]
    private var askedAllAt = -Double.infinity
    private var latest: (device: AudioDeviceID, output: SoundOutput)?

    func check() -> SoundNews {
        let apps = list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
        usesSound = usesSound.filter { apps.contains($0.key) }
        for app in apps where usesSound[app] == nil { follow(app) }

        let now = ProcessInfo.processInfo.systemUptime
        let asksAll = now - askedAllAt >= Self.asksAllAfter
        if asksAll { askedAllAt = now }
        let recording = apps.filter { (asksAll || usesSound[$0] == true) && read($0, kAudioProcessPropertyIsRunningInput) == UInt32(1) }
        // Asked again next time, whatever was announced.
        for app in recording { usesSound[app] = true }
        return SoundNews(output: output(), listeners: recording.map { text($0, kAudioProcessPropertyBundleID) ?? "unknown" }.sorted())
    }

    private func follow(_ app: AudioObjectID) {
        var address = address(kAudioProcessPropertyIsRunning, kAudioObjectPropertyScopeGlobal)
        // Before the question, so that no change falls in between. It ends by itself when the app quits.
        AudioObjectAddPropertyListenerBlock(app, &address, queue) { [weak self] _, _ in
            self?.assumeIsolated { $0.noteUse(of: app) }
        }
        usesSound[app] = false
        noteUse(of: app)
    }

    private func noteUse(of app: AudioObjectID) {
        if usesSound[app] != nil { usesSound[app] = read(app, kAudioProcessPropertyIsRunning) == UInt32(1) }
    }

    private func output() -> SoundOutput? {
        guard let device: AudioDeviceID = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice),
              device != kAudioObjectUnknown else { return nil }
        // The rest does not change while the device is connected.
        if let latest, latest.device == device { return latest.output }
        latest = describe(device).map { (device, $0) }
        return latest?.output
    }

    private func describe(_ device: AudioDeviceID) -> SoundOutput? {
        guard let id = text(device, kAudioDevicePropertyDeviceUID) else { return nil }
        let scope = kAudioObjectPropertyScopeOutput
        let rate: Double = read(device, kAudioDevicePropertyNominalSampleRate) ?? 48_000
        let parts: [UInt32?] = [
            read(device, kAudioDevicePropertyLatency, scope),
            read(device, kAudioDevicePropertySafetyOffset, scope),
            read(device, kAudioDevicePropertyBufferFrameSize, scope),
            list(device, kAudioDevicePropertyStreams, scope).first.flatMap { read($0, kAudioStreamPropertyLatency) },
        ]
        let frames = parts.compactMap(\.self).reduce(0) { $0 + Double($1) }
        return SoundOutput(id: id, name: text(device, kAudioObjectPropertyName) ?? "this output",
                           reportedDelayMS: (frames / rate * 1000).rounded())
    }

    // MARK: Core Audio

    private func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func read<Value: BitwiseCopyable>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Value? {
        var address = address(selector, scope)
        var size = UInt32(MemoryLayout<Value>.size)
        return withUnsafeTemporaryAllocation(of: Value.self, capacity: 1) { buffer in
            let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!)
            return status == noErr ? buffer[0] : nil
        }
    }

    private func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr,
              let text = value?.takeRetainedValue() as String?, !text.isEmpty else { return nil }
        return text
    }

    private func list(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                      _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var address = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var items = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &items) == noErr else { return [] }
        // An app may have gone between the two questions.
        return Array(items.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }
}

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

/// Checks once a second which output plays the sound, and whether any app uses a microphone.
///
/// It asks every app that uses sound whether it is recording. Asking the microphone instead would miss every
/// microphone but the default one, and headsets that count as in use when they only play music.
actor SoundWatcher {
    private let queue = DispatchSerialQueue(label: "sound-watcher", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func check() -> SoundNews {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let listeners = list(system, kAudioHardwarePropertyProcessObjectList)
            .filter { read($0, kAudioProcessPropertyIsRunningInput) == UInt32(1) }
            .map { text($0, kAudioProcessPropertyBundleID) ?? "unknown" }
        return SoundNews(output: output(), listeners: listeners.sorted())
    }

    private func output() -> SoundOutput? {
        guard let device: AudioDeviceID = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice),
              device != kAudioObjectUnknown, let id = text(device, kAudioDevicePropertyDeviceUID) else { return nil }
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

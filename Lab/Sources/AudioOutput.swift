import CoreAudio

/// The sound output in use, and how much delay macOS says it adds.
nonisolated struct AudioOutput: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case builtIn, bluetooth, other
    }

    var id: String
    var name: String
    var kind: Kind
    var reportedDelayMS: Double

    static func current() -> AudioOutput? {
        guard let device: AudioDeviceID = read(AudioObjectID(kAudioObjectSystemObject),
                                               kAudioHardwarePropertyDefaultOutputDevice),
              device != kAudioObjectUnknown else { return nil }

        let transport: UInt32 = read(device, kAudioDevicePropertyTransportType) ?? 0
        let kind: Kind = switch transport {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        default: .other
        }

        let output = kAudioObjectPropertyScopeOutput
        let rate: Double = read(device, kAudioDevicePropertyNominalSampleRate) ?? 48_000
        let parts: [UInt32?] = [
            read(device, kAudioDevicePropertyLatency, output),
            read(device, kAudioDevicePropertySafetyOffset, output),
            read(device, kAudioDevicePropertyBufferFrameSize, output),
            firstOutputStream(device).flatMap { read($0, kAudioStreamPropertyLatency) },
        ]
        let frames = parts.compactMap(\.self).reduce(0) { $0 + Double($1) }

        return AudioOutput(
            id: text(device, kAudioDevicePropertyDeviceUID) ?? "\(device)",
            name: text(device, kAudioObjectPropertyName) ?? "Unknown output",
            kind: kind,
            reportedDelayMS: frames / rate * 1000
        )
    }

    /// Whether any app is recording from the default microphone. Reading this flag does not listen to anything.
    static func microphoneInUse() -> Bool? {
        guard let device: AudioDeviceID = read(AudioObjectID(kAudioObjectSystemObject),
                                               kAudioHardwarePropertyDefaultInputDevice),
              device != kAudioObjectUnknown,
              let running: UInt32 = read(device, kAudioDevicePropertyDeviceIsRunningSomewhere) else { return nil }
        return running != 0
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<Value: BitwiseCopyable>(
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

    private static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func firstOutputStream(_ device: AudioDeviceID) -> AudioStreamID? {
        var address = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        var streams = [AudioStreamID](repeating: 0, count: Int(size) / MemoryLayout<AudioStreamID>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &streams) == noErr else { return nil }
        return streams.first
    }
}

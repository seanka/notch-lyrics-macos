/// Decides whether the apps that listen to a microphone are a reason to hide the lyrics.
public enum MicrophoneRule {
    /// Part of macOS, for Siri and speech recognition. It can listen all day, so it says nothing about a call.
    static let ignored: Set<String> = ["com.apple.CoreSpeech"]

    /// `listeners` are bundle IDs. An app without one counts, because it could be a call.
    public static func hidesLyrics(listeners: [String]) -> Bool {
        listeners.contains { !ignored.contains($0) }
    }
}

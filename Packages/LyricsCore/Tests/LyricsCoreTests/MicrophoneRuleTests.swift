import Testing
@testable import LyricsCore

struct MicrophoneRuleTests {
    @Test func speechRecognitionInTheBackgroundIsNotACall() {
        #expect(!MicrophoneRule.hidesLyrics(listeners: []))
        #expect(!MicrophoneRule.hidesLyrics(listeners: ["com.apple.CoreSpeech"]))
    }

    @Test func anyOtherListenerHidesTheLyrics() {
        #expect(MicrophoneRule.hidesLyrics(listeners: ["com.example.calls"]))
        #expect(MicrophoneRule.hidesLyrics(listeners: ["com.apple.CoreSpeech", "com.example.calls"]))
        #expect(MicrophoneRule.hidesLyrics(listeners: ["unknown"]))
    }
}

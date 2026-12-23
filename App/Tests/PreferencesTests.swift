import AppKit
import Testing

/// The settings the user already has must survive every new version. So never change the values in here.
final class PreferencesTests {
    private let folder = URL.temporaryDirectory.appending(path: "NotchLyricsTests/\(UUID().uuidString)")
    private let store: UserDefaults
    private let preferences: Preferences

    init() {
        store = .empty(in: folder)
        preferences = Preferences(store: store)
    }

    isolated deinit { try? FileManager.default.removeItem(at: folder) }

    /// Only compares the two stores and looks at no value.
    @Test func theAppUsesItsOwnStore() {
        #expect(Preferences().store === UserDefaults.standard)
    }

    /// As version 0.8 has written it, each one different from its default.
    @Test func theSettingsOfVersion08AreRead() {
        store.set(true, forKey: "drawsAtNotch")
        store.set(false, forKey: "looksUpOnline")
        store.set(false, forKey: "savesLog")
        store.set(true, forKey: "highlightsWords")
        store.set(true, forKey: "showsTitle")
        store.set(18, forKey: "textSize")
        store.set(Data(#"{"key":"l","keyCode":37,"modifiers":786432}"#.utf8), forKey: "shortcut")
        store.set(["AA-BB-CC:output": 0.25, "BuiltInSpeakerDevice": -0.1], forKey: "delays")

        #expect(preferences.drawsAtNotch && !preferences.looksUpOnline && !preferences.savesLog)
        #expect(preferences.highlightsWords && preferences.showsTitle && preferences.textSize == .large)
        #expect(preferences.shortcut?.label == "⌃⌥L" && preferences.shortcut?.keyCode == 37)
        #expect(preferences.delay(for: "AA-BB-CC:output") == 0.25 && preferences.delay(for: "BuiltInSpeakerDevice") == -0.1)
        #expect(preferences.delay(for: "another") == 0)
    }

    @Test func withoutSettingsTheDefaultsApply() {
        #expect(!preferences.drawsAtNotch && preferences.looksUpOnline && preferences.savesLog)
        #expect(!preferences.highlightsWords && !preferences.showsTitle && preferences.textSize == .small)
        #expect(preferences.shortcut == nil && preferences.delay(for: "BuiltInSpeakerDevice") == 0)
    }

    /// So that going back to version 0.8 loses nothing either.
    @Test func theSettingsAreWrittenAsInVersion08() throws {
        preferences.drawsAtNotch = true
        preferences.looksUpOnline = false
        preferences.savesLog = false
        preferences.highlightsWords = true
        preferences.showsTitle = true
        preferences.textSize = .medium
        let keys = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .option], timestamp: 0, windowNumber: 0, context: nil,
                                    characters: "l", charactersIgnoringModifiers: "l", isARepeat: false, keyCode: 37)!
        preferences.shortcut = Shortcut(event: keys)
        preferences.setDelay(0.25, for: "a")
        preferences.setDelay(0.5, for: "b")
        preferences.setDelay(0, for: "b")

        for (key, value) in ["drawsAtNotch": true, "looksUpOnline": false, "savesLog": false, "highlightsWords": true, "showsTitle": true] {
            #expect(store.object(forKey: key) as? Bool == value, "\(key)")
        }
        #expect(store.object(forKey: "textSize") as? Int == 16)
        #expect(store.object(forKey: "delays") as? [String: Double] == ["a": 0.25])
        let shortcut = try #require(store.object(forKey: "shortcut") as? Data)
        let fields = try #require(JSONSerialization.jsonObject(with: shortcut) as? NSDictionary)
        #expect(fields == ["key": "l", "keyCode": 37, "modifiers": 786_432] as NSDictionary)

        preferences.shortcut = nil
        #expect(store.object(forKey: "shortcut") == nil)
    }
}

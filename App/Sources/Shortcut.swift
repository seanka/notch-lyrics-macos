import AppKit
import Carbon.HIToolbox

/// A key with modifiers, such as ⌃⌥L.
nonisolated struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt
    /// The character on the key, as it was when the user pressed it.
    var key: String

    private static let usable: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var label: String {
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { flags.contains($0.0) }.map(\.1).joined() + (Self.name(of: key) ?? key.uppercased())
    }

    /// Function and arrow keys arrive as private characters that no typeface can show.
    private static func name(of key: String) -> String? {
        if key == "Space" { return key }
        guard let code = key.unicodeScalars.first.map({ Int($0.value) }) else { return nil }
        if (NSF1FunctionKey...NSF35FunctionKey).contains(code) { return "F\(code - NSF1FunctionKey + 1)" }
        return [NSUpArrowFunctionKey: "↑", NSDownArrowFunctionKey: "↓", NSLeftArrowFunctionKey: "←", NSRightArrowFunctionKey: "→",
                NSHomeFunctionKey: "↖", NSEndFunctionKey: "↘", NSPageUpFunctionKey: "⇞", NSPageDownFunctionKey: "⇟",
                NSDeleteFunctionKey: "⌦"][code]
    }

    /// Nil unless Control or Option is held. A plain key would stop working everywhere else, and Command alone belongs to
    /// the apps: with ⌘C taken, nothing could be copied any more.
    @MainActor init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(Self.usable)
        guard !flags.isDisjoint(with: [.control, .option]),
              let key = event.charactersIgnoringModifiers?.trimmingCharacters(in: .controlCharacters), !key.isEmpty else { return nil }
        keyCode = UInt32(event.keyCode)
        modifiers = flags.rawValue
        self.key = key == " " ? "Space" : key
    }

    var carbonModifiers: UInt32 {
        let keys: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        return keys.filter { flags.contains($0.0) }.reduce(0) { $0 | UInt32($1.1) }
    }
}

/// Makes one shortcut work in every app. Needs no permission.
final class ShortcutListener {
    var pressed: () -> Void = {}
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// False if macOS or another app already uses this shortcut.
    func listen(for shortcut: Shortcut?) -> Bool {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let shortcut else { return true }
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x4E4C_5943), id: 1)
        return RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id, GetApplicationEventTarget(),
                                   OptionBits(kEventHotKeyExclusive), &hotKey) == noErr
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let listener = Unmanaged<ShortcutListener>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { listener.pressed() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}

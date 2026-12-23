import AppKit
import LyricsCore

extension TimingStep {
    /// What one press moves at this moment.
    @MainActor static var now: Double { NSEvent.modifierFlags.contains(.option) ? fine : normal }
}

/// A line of the menu that moves the lyrics: what for, Earlier, how far by now, Later, and back to zero.
///
/// The menu stays open while it is used, so that the user can watch the lyrics move at the notch.
final class TimingRow: NSView {
    struct Content: Equatable {
        var name: String
        /// Nil while there is nothing to move.
        var seconds: Double?
        var limit: Double
    }

    let earlier = NSButton(title: "Earlier", target: nil, action: nil)
    let later = NSButton(title: "Later", target: nil, action: nil)
    let back = NSButton(title: "", target: nil, action: nil)
    private let name = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")

    private(set) var content: Content
    private let read: () -> Content
    private let move: (Double) -> Void
    private let reset: () -> Void
    private let step: () -> Double

    init(read: @escaping () -> Content, move: @escaping (Double) -> Void, reset: @escaping () -> Void, step: @escaping () -> Double) {
        self.read = read
        self.move = move
        self.reset = reset
        self.step = step
        content = read()
        super.init(frame: CGRect(x: 0, y: 0, width: 424, height: 28))
        autoresizingMask = .width
        build()
        show()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        for (button, action) in [(earlier, #selector(pressEarlier)), (later, #selector(pressLater)), (back, #selector(pressBack))] {
            button.target = self
            button.action = action
            button.controlSize = .small
            button.font = .menuFont(ofSize: NSFont.smallSystemFontSize)
            button.refusesFirstResponder = true
            button.setContentHuggingPriority(.required, for: .horizontal)
        }
        for button in [earlier, later] {
            // Repeats while it is held down.
            button.isContinuous = true
            button.setPeriodicDelay(0.4, interval: 0.15)
            button.toolTip = "Hold it down to go on. Hold Option for small steps."
        }
        back.isBordered = false
        back.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: nil)
        back.toolTip = "Back to no shift"

        name.font = .menuFont(ofSize: 0)
        name.lineBreakMode = .byTruncatingMiddle
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The name takes the room that is left, so the buttons of all rows are in line.
        name.setContentHuggingPriority(.init(1), for: .horizontal)
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        value.alignment = .center

        let row = NSStackView(views: [name, earlier, value, later, back])
        row.spacing = 6
        row.setCustomSpacing(12, after: name)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 30),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            // Always the same, so that nothing moves under the pointer when the number changes.
            value.widthAnchor.constraint(equalToConstant: 88),
            earlier.widthAnchor.constraint(equalTo: later.widthAnchor),
            back.widthAnchor.constraint(equalToConstant: 16),
        ])
    }

    /// Follows the engine while the menu is open. Draws nothing unless something is different.
    func update() {
        let new = read()
        guard new != content else { return }
        content = new
        show()
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    private func show() {
        if name.stringValue != content.name {
            name.stringValue = content.name
            name.toolTip = content.name
            earlier.setAccessibilityLabel("Lyrics earlier, \(content.name)")
            later.setAccessibilityLabel("Lyrics later, \(content.name)")
            back.setAccessibilityLabel("Lyrics back to no shift, \(content.name)")
        }
        value.stringValue = valueText
        let seconds = content.seconds
        earlier.isEnabled = seconds.map { $0 > -content.limit } ?? false
        later.isEnabled = seconds.map { $0 < content.limit } ?? false
        back.isEnabled = seconds.map { $0 != 0 } ?? false
    }

    private var valueText: String { content.seconds.map { delayText($0) } ?? "no lyrics" }

    @objc private func pressEarlier() { if earlier.isEnabled { move(-step()) } }
    @objc private func pressLater() { if later.isEnabled { move(step()) } }
    @objc private func pressBack() { if back.isEnabled { reset() } }

    // MARK: Keyboard

    /// Of all views in the menu, only one gets the keys. The menu asks for this when it highlights the row.
    func takeKeys() {
        takesKeys = true
        window?.makeFirstResponder(self)
    }

    /// Not before it is asked: a menu highlights a row that wants the keys as soon as it opens.
    override var acceptsFirstResponder: Bool { takesKeys }
    private var takesKeys = false

    /// The menu has already used the keys it knows, such as up, down and Escape. The rest must not beep.
    override func keyDown(with event: NSEvent) {
        guard enclosingMenuItem?.isHighlighted == true else { return }
        press(event.keyCode, event.charactersIgnoringModifiers)
    }

    func press(_ key: UInt16, _ characters: String?) {
        switch key {
        case 123: pressEarlier()  // Left
        case 124: pressLater()  // Right
        case _ where characters == "0": pressBack()
        default: break
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard enclosingMenuItem?.isHighlighted == true else { return }
        NSColor.unemphasizedSelectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
    }

    // MARK: VoiceOver

    /// The row counts as one control that goes up and down. Its three buttons can be reached as well.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .incrementor }
    override func accessibilityLabel() -> String? { "Timing of the lyrics, \(content.name)" }
    override func accessibilityValue() -> Any? { valueText }
    override func isAccessibilityEnabled() -> Bool { content.seconds != nil }

    override func accessibilityPerformIncrement() -> Bool {
        guard later.isEnabled else { return false }
        pressLater()
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        guard earlier.isEnabled else { return false }
        pressEarlier()
        return true
    }
}

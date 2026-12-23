import AppKit
import Observation
import Testing

struct SettingsWindowTests {
    private let stage = Stage()

    /// The window is made but never shown.
    @Test func aClosedWindowIsGone() async {
        let presenter = SettingsPresenter(engine: stage.engine)
        weak var content: NSViewController?
        do {
            let window = presenter.makeWindow()
            content = window.contentViewController
            #expect(content != nil)
            window.close()
        }
        #expect(presenter.window == nil)
        #expect(await stage.until(2) { content == nil })
    }

    /// Readings arrive once a second. If the window followed them, it would be laid out again every time.
    @Test func readingsDoNotDisturbTheWindow() async {
        #expect(await stage.open())
        let changes = Locked(0)
        withObservationTracking {
            let engine = stage.engine
            _ = (engine.contact, engine.delay, engine.output, engine.drawsAtNotch, engine.hasNotch, engine.textSize, engine.shortcut, engine.shortcutIsTaken)
        } onChange: {
            changes.with { $0 += 1 }
        }
        let questions = stage.spotify.questions
        try? await Task.sleep(for: .seconds(2.5))
        #expect(stage.spotify.questions >= questions + 2)
        #expect(changes.with(\.self) == 0)
    }
}

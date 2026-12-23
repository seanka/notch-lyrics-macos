import AppKit
import Observation
import ServiceManagement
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
            _ = (engine.highlightsWords, engine.showsTitle, engine.looksUpOnline, engine.log.writesByItself, engine.log.problem)
        } onChange: {
            changes.with { $0 += 1 }
        }
        let questions = stage.spotify.questions
        try? await Task.sleep(for: .seconds(2.5))
        #expect(stage.spotify.questions >= questions + 2)
        #expect(changes.with(\.self) == 0)
    }

    @Test func everyPageFitsOnASmallScreen() throws {
        let window = SettingsPresenter(engine: stage.engine).makeWindow()
        let pages = try #require(window.contentViewController as? NSTabViewController)
        #expect(pages.tabViewItems.map(\.label) == ["General", "Lyrics", "Privacy"])
        for (index, item) in pages.tabViewItems.enumerated() {
            pages.selectedTabViewItemIndex = index
            #expect(window.title == "Notch Lyrics")
            let size = try #require(item.viewController?.view.fittingSize)
            #expect(size.width == 460 && (150...650).contains(size.height), "\(item.label): \(size)")
        }
        window.close()
    }

    /// Tests run at the same time. With shared settings, some of them failed now and then.
    @Test func noTestSeesTheSettingsOfAnother() {
        let other = Stage()
        stage.engine.setHighlightsWords(true)
        stage.engine.setTextSize(.large)
        #expect(!other.preferences.highlightsWords && other.preferences.textSize == .small)
        #expect(!Stage().engine.highlightsWords)
    }

    @Test func theEventLogCanBeTurnedOffAndOn() {
        stage.engine.setSavesLog(false)
        #expect(!stage.engine.log.writesByItself && !stage.preferences.savesLog)
        stage.engine.setSavesLog(true)
        #expect(stage.engine.log.writesByItself && stage.preferences.savesLog)
    }

    /// The switch says "off", so nothing about the user's music may leave the Mac.
    @Test func nothingIsLookedUpWhileTheNotchIsOff() async {
        let stage = Stage(drawsAtNotch: false)
        stage.engine.start()
        #expect(await stage.until(5) { stage.engine.state.trackID != nil })
        try? await Task.sleep(for: .seconds(1.5))
        #expect(stage.requests.with(\.self) == 0 && stage.engine.found == nil)
        #expect(stage.spotify.questions <= 2, "and Spotify is asked less often")

        stage.engine.setDrawsAtNotch(true)
        #expect(await stage.until(5) { stage.isRight() })
        #expect(stage.requests.with(\.self) > 0)

        // Off again: the next song is not looked up either.
        stage.engine.setDrawsAtNotch(false)
        let asked = stage.requests.with(\.self)
        stage.spotify.play("spotify:track:b", from: 5)
        #expect(await stage.until(6) { stage.engine.state.trackID == "spotify:track:b" })
        try? await Task.sleep(for: .seconds(1.5))
        #expect(stage.requests.with(\.self) == asked)
    }
}

struct LoginSwitchTests {
    /// Stands in for macOS, so that no test ever adds a real login item.
    private final class FakeLogin {
        var status = SMAppService.Status.notFound
        var asked: [String] = []
        var error: (any Error)?

        func item(at place: String = "/Applications/Notch Lyrics.app") -> LoginItem {
            LoginItem(place: URL(filePath: place), status: { self.status },
                      register: { self.asked.append("on"); if let error = self.error { throw error }; self.status = .enabled },
                      unregister: { self.asked.append("off"); self.status = .notRegistered })
        }
    }

    private let login = FakeLogin()

    @Test func offUntilTheUserTurnsItOn() {
        let toggle = LoginSwitch(login.item())
        #expect(toggle.state == .off && login.asked.isEmpty)
        toggle.turn(true)
        #expect(toggle.state == .on)
        toggle.turn(false)
        #expect(toggle.state == .off && toggle.problem == nil)
        #expect(login.asked == ["on", "off"])
    }

    @Test func aChangeInSystemSettingsShowsWhenTheUserComesBack() {
        let toggle = LoginSwitch(login.item())
        login.status = .enabled
        toggle.refresh()
        #expect(toggle.state == .on)
        login.status = .requiresApproval
        toggle.refresh()
        #expect(toggle.state == .needsApproval && login.asked.isEmpty)
    }

    @Test func aFailureIsShown() {
        login.error = CocoaError(.fileNoSuchFile)
        let toggle = LoginSwitch(login.item())
        toggle.turn(true)
        #expect(toggle.state == .off && toggle.problem != nil)
        toggle.refresh()
        #expect(toggle.problem == nil)
    }

    @Test(arguments: ["/Users/a/notch-lyrics/build.noindex/Release/NotchLyrics.app", "/Applications/Old/Notch Lyrics.app", "/tmp/Notch Lyrics.app"])
    func aCopyInAnotherPlaceCannotBecomeTheLoginItem(place: String) {
        let toggle = LoginSwitch(login.item(at: place))
        toggle.turn(true)
        #expect(toggle.state == .notInstalled && login.asked.isEmpty)
    }
}

import AppKit
import ServiceManagement
import Testing

struct StatusMenuTests {
    /// Stands in for macOS, so that no test ever adds a real login item.
    private final class FakeLogin {
        var status = SMAppService.Status.notFound
        var asked: [String] = []

        func item(at place: String = "/Applications/Notch Lyrics.app") -> LoginItem {
            LoginItem(place: URL(filePath: place), status: { self.status },
                      register: { self.asked.append("on"); self.status = .enabled },
                      unregister: { self.asked.append("off"); self.status = .notRegistered })
        }
    }

    private let stage = Stage()
    private let login = FakeLogin()

    private func item(_ start: String, in menu: StatusMenu) -> NSMenuItem? {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.menuNeedsUpdate(list)
        return list.items.first { $0.title.hasPrefix(start) }
    }

    private func click(_ item: NSMenuItem?) {
        guard let item, let action = item.action else { return }
        _ = item.target?.perform(action, with: item)
    }

    @Test func openAtLoginIsOffUntilTheUserTurnsItOn() {
        let menu = StatusMenu(engine: stage.engine, login: login.item())
        #expect(item("Open at Login", in: menu)?.state == .off)
        #expect(login.asked.isEmpty)
        click(item("Open at Login", in: menu))
        #expect(item("Open at Login", in: menu)?.state == .on)
        click(item("Open at Login", in: menu))
        #expect(item("Open at Login", in: menu)?.state == .off)
        #expect(login.asked == ["on", "off"])
    }

    @Test func aChangeInSystemSettingsShowsTheNextTimeTheMenuOpens() {
        let menu = StatusMenu(engine: stage.engine, login: login.item())
        login.status = .enabled
        #expect(item("Open at Login", in: menu)?.state == .on)
        login.status = .requiresApproval
        let waiting = item("Open at Login", in: menu)
        #expect(waiting?.state == .mixed && waiting?.title.contains("System Settings") == true)
        #expect(login.asked.isEmpty)
    }

    @Test(arguments: ["/Users/a/notch-lyrics/build.noindex/Release/NotchLyrics.app", "/Applications/Old/Notch Lyrics.app", "/tmp/Notch Lyrics.app"])
    func aCopyInAnotherPlaceCannotBecomeTheLoginItem(place: String) throws {
        let item = login.item(at: place)
        #expect(item.state == .notInstalled)
        try item.turn(true)
        #expect(login.asked.isEmpty)
        let shown = self.item("Open at Login", in: StatusMenu(engine: stage.engine, login: item))
        #expect(shown?.isEnabled == false)
    }

    @Test func theMenuTurnsTheEventLogOffAndOn() {
        let menu = StatusMenu(engine: stage.engine, login: login.item())
        defer { Preferences.savesLog = true }
        #expect(item("Keep an Event Log", in: menu)?.state == .on)
        click(item("Keep an Event Log", in: menu))
        #expect(item("Keep an Event Log", in: menu)?.state == .off)
        #expect(!stage.engine.log.writesByItself && !Preferences.savesLog)
        click(item("Keep an Event Log", in: menu))
        #expect(stage.engine.log.writesByItself && Preferences.savesLog)
    }
}

import Foundation
import Observation
import ServiceManagement

/// Opens the app when the user logs in. macOS keeps the setting and the user can change it in System Settings, so it is
/// asked for every time and never remembered here.
struct LoginItem {
    enum State: Equatable {
        case on, off
        /// The user turned it off in System Settings, and only there can it be turned on again.
        case needsApproval
        /// This copy is not in Applications. It could be deleted or replaced any time, for example by the next build.
        case notInstalled
    }

    // Tests replace these.
    var place = Bundle.main.bundleURL
    var status: () -> SMAppService.Status = { SMAppService.mainApp.status }
    var register: () throws -> Void = { try SMAppService.mainApp.register() }
    var unregister: () throws -> Void = { try SMAppService.mainApp.unregister() }

    var state: State {
        guard place.deletingLastPathComponent().standardizedFileURL.path(percentEncoded: false) == "/Applications/" else { return .notInstalled }
        return switch status() {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    /// Does nothing unless the present state allows it.
    func turn(_ on: Bool) throws {
        switch state {
        case .off where on: try register()
        case .on where !on: try unregister()
        default: break
        }
    }
}

/// "Open at Login" for the settings window.
@Observable
final class LoginSwitch {
    private(set) var state: LoginItem.State
    /// What macOS said if it did not work.
    private(set) var problem: String?
    @ObservationIgnored private let item: LoginItem

    init(_ item: LoginItem = LoginItem()) {
        self.item = item
        state = item.state
    }

    /// Asked again whenever the user comes back, because it can change in System Settings.
    func refresh() {
        state = item.state
        problem = nil
    }

    func turn(_ on: Bool) {
        var error: (any Error)?
        do { try item.turn(on) } catch let failure { error = failure }
        refresh()
        // macOS also reports an error if the user turned it off in System Settings before. The window says so anyway.
        if state != .needsApproval { problem = error?.localizedDescription }
    }
}

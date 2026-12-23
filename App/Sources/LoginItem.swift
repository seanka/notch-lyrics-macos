import Foundation
import ServiceManagement

/// Opens the app when the user logs in. macOS keeps the setting and the user can change it in System Settings, so it is
/// asked for every time and never remembered here.
struct LoginItem {
    enum State {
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

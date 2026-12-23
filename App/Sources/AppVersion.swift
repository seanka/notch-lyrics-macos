import Foundation

/// The version and the build, as they are in project.yml. Tests run without either.
enum AppVersion {
    static let number = text("CFBundleShortVersionString")
    static let build = text("CFBundleVersion")

    private static func text(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "unknown"
    }
}

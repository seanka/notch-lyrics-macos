// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LyricsCore",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "LyricsCore", targets: ["LyricsCore"]),
        .library(name: "LyricsLibrary", targets: ["LyricsLibrary"]),
    ],
    targets: [
        // Logic only: no windows, no network, no files.
        .target(name: "LyricsCore"),
        // Asks LRCLIB and keeps what it said. Apart from the app, so that it can be tested without a window or a signature.
        .target(name: "LyricsLibrary", dependencies: ["LyricsCore"]),
        // Lists which lyrics are chosen for a list of songs, and why.
        .executableTarget(name: "LyricsCheck", dependencies: ["LyricsCore", "LyricsLibrary"]),
        // Counts how often the music moved the shelf, from the app's event logs.
        .executableTarget(name: "LogCheck", dependencies: ["LyricsCore"]),
        .testTarget(name: "LyricsCoreTests", dependencies: ["LyricsCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "LyricsLibraryTests", dependencies: ["LyricsCore", "LyricsLibrary"]),
    ],
    swiftLanguageModes: [.v6]
)

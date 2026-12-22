// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LyricsCore",
    platforms: [.macOS("27.0")],
    products: [.library(name: "LyricsCore", targets: ["LyricsCore"])],
    targets: [
        .target(name: "LyricsCore"),
        .testTarget(name: "LyricsCoreTests", dependencies: ["LyricsCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)

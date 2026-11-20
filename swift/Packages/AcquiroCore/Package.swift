// swift-tools-version: 6.2
import PackageDescription

// Platform-independent logic. No UIKit/SwiftUI here, so `swift test` runs on
// the Mac with no simulator. Each target is one domain; the UI layer in
// ../../App depends on them, never the reverse.
let package = Package(
    name: "AcquiroCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "BibleKit", targets: ["BibleKit"]),
        .library(name: "DictionaryKit", targets: ["DictionaryKit"]),
        .library(name: "SettingsKit", targets: ["SettingsKit"]),
    ],
    targets: [
        .target(name: "BibleKit"),
        .target(name: "DictionaryKit"),
        .target(name: "SettingsKit", dependencies: ["BibleKit"]),
        .testTarget(name: "BibleKitTests", dependencies: ["BibleKit"]),
        .testTarget(name: "DictionaryKitTests", dependencies: ["DictionaryKit"]),
        .testTarget(name: "SettingsKitTests", dependencies: ["SettingsKit"]),
    ]
)

// swift-tools-version: 6.2
import PackageDescription

// Platform-independent logic. No UIKit/SwiftUI here, so `swift test` runs on
// the Mac with no simulator. Each target is one domain; the UI layer in
// ../../App depends on them, never the reverse.
let package = Package(
    name: "AcquiroCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "LookupKit", targets: ["LookupKit"]),
        .library(name: "ComponentsKit", targets: ["ComponentsKit"]),
        .library(name: "AboutKit", targets: ["AboutKit"]),
        .library(name: "CredentialsKit", targets: ["CredentialsKit"]),
        .library(name: "BibleKit", targets: ["BibleKit"]),
        .library(name: "DictionaryKit", targets: ["DictionaryKit"]),
        .library(name: "SettingsKit", targets: ["SettingsKit"]),
        .library(name: "LibraryKit", targets: ["LibraryKit"]),
        .library(name: "MigrationKit", targets: ["MigrationKit"]),
        .library(name: "SearchKit", targets: ["SearchKit"]),
        .library(name: "WordAudioKit", targets: ["WordAudioKit"]),
        .library(name: "AIKit", targets: ["AIKit"]),
        .library(name: "ListenKit", targets: ["ListenKit"]),
        .library(name: "ImageSearchKit", targets: ["ImageSearchKit"]),
    ],
    targets: [
        .target(name: "LookupKit", dependencies: ["BibleKit", "DictionaryKit", "ListenKit", "AIKit"]),
        .testTarget(name: "LookupKitTests", dependencies: ["LookupKit", "BibleKit", "DictionaryKit", "ListenKit", "AIKit", "ImageSearchKit"]),
        .target(name: "ComponentsKit"),
        .testTarget(name: "ComponentsKitTests", dependencies: ["ComponentsKit"], resources: [.copy("Fixtures")]),
        .target(name: "CredentialsKit"),
        .testTarget(name: "CredentialsKitTests", dependencies: ["CredentialsKit"]),
        .target(name: "BibleKit"),
        .systemLibrary(name: "CSQLite"),
        .target(name: "DictionaryKit", dependencies: ["CSQLite"], exclude: ["README.md"]),
        .target(name: "SettingsKit", dependencies: ["BibleKit"]),
        .target(name: "LibraryKit", dependencies: ["BibleKit", "SettingsKit"]),
        .target(name: "MigrationKit", dependencies: ["BibleKit", "SettingsKit", "LibraryKit", "CredentialsKit"]),
        .target(name: "SearchKit", dependencies: ["BibleKit", "LibraryKit", "SettingsKit"]),
        .testTarget(name: "SearchKitTests", dependencies: ["SearchKit", "BibleKit", "LibraryKit", "SettingsKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "MigrationKitTests", dependencies: ["MigrationKit", "BibleKit", "SettingsKit", "LibraryKit", "CredentialsKit"]),
        .testTarget(name: "LibraryKitTests", dependencies: ["LibraryKit", "SettingsKit", "BibleKit"]),
        .testTarget(name: "BibleKitTests", dependencies: ["BibleKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "DictionaryKitTests", dependencies: ["DictionaryKit"], resources: [.copy("Fixtures")]),
        .target(name: "AboutKit"),
        .testTarget(name: "AboutKitTests", dependencies: ["AboutKit"]),
        .target(name: "WordAudioKit", dependencies: ["SettingsKit"]),
        .testTarget(name: "WordAudioKitTests", dependencies: ["WordAudioKit", "SettingsKit"]),
        .target(name: "AIKit", dependencies: ["SettingsKit", "CredentialsKit"]),
        .testTarget(name: "AIKitTests", dependencies: ["AIKit", "SettingsKit", "CredentialsKit"], resources: [.copy("Fixtures")]),
        .target(name: "ImageSearchKit", dependencies: ["AIKit"]),
        .testTarget(name: "ImageSearchKitTests", dependencies: ["ImageSearchKit", "AIKit"]),
        .target(name: "ListenKit", dependencies: ["SettingsKit"]),
        .testTarget(name: "ListenKitTests", dependencies: ["ListenKit", "SettingsKit"], resources: [.copy("Fixtures")]),
        .testTarget(name: "SettingsKitTests", dependencies: ["SettingsKit", "BibleKit"], resources: [.copy("Fixtures")]),
    ]
)

// swift-tools-version: 6.2
// SPDX-License-Identifier: MIT

import PackageDescription

/// Views live on the main thread, so code around them does by default.
let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "Tare",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "TareApp", targets: ["TareApp"]),
        .executable(name: "TareAgent", targets: ["TareAgent"]),
        .executable(name: "tare", targets: ["TareCLI"]),
    ],
    targets: [
        // Declarations for the few kernel interfaces that have no Swift overlay.
        .target(name: "CTare", linkerSettings: [.linkedFramework("IOKit")]),
        // Everything that measures. No AppKit, so it can be tested and scripted.
        .target(name: "TareCore", dependencies: ["CTare"]),
        // The few views that the window and the menu share.
        .target(name: "TareUI", dependencies: ["TareCore"], swiftSettings: mainActor),
        // The window. It runs only while it is open.
        .executableTarget(name: "TareApp", dependencies: ["TareCore", "TareUI"], swiftSettings: mainActor),
        // The menu bar item. The only part that ever runs in the background.
        .executableTarget(name: "TareAgent", dependencies: ["TareCore", "TareUI"], swiftSettings: mainActor),
        // `tare` for the terminal.
        .executableTarget(name: "TareCLI", dependencies: ["TareCore"]),
        .testTarget(name: "TareCoreTests", dependencies: ["TareCore"]),
    ]
)

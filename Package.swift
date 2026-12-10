// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Unhook",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "UnhookCore", targets: ["UnhookCore"]),
        .executable(name: "Unhook", targets: ["Unhook"]),
    ],
    targets: [
        // The pure cleaner: no AppKit, no network. Rules live in Resources/rules.json.
        .target(
            name: "UnhookCore",
            path: "Sources/UnhookCore",
            // test data and the tracker explanations: read by the tests, the website and (later) Raycast, not by the app
            exclude: ["Resources/cases.json", "Resources/trackers.json"],
            resources: [.copy("Resources/rules.json")]
        ),
        // The menu bar app.
        .executableTarget(name: "Unhook", dependencies: ["UnhookCore"], path: "Sources/Unhook"),
        .testTarget(name: "UnhookCoreTests", dependencies: ["UnhookCore"], path: "Tests/UnhookCoreTests"),
    ]
)

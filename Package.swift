// swift-tools-version:5.9
import PackageDescription

// Builds with the Command Line Tools alone (no Xcode needed); see scripts/.
// WinTab.xcodeproj compiles the same sources.
let package = Package(
    name: "WinTab",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "WinTab",
            path: "WinTab",
            exclude: ["Resources"]
        ),
        // A small app with known windows, driven by the integration tests.
        .executableTarget(name: "FixtureApp", path: "Tests/FixtureApp"),
        .testTarget(name: "UnitTests", dependencies: ["WinTab"], path: "Tests/UnitTests"),
        .testTarget(
            name: "IntegrationTests",
            dependencies: ["WinTab", "FixtureApp"],
            path: "Tests/IntegrationTests"
        ),
    ]
)

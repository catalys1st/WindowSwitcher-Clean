// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WindowSwitcher",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "WindowSwitcher",
            targets: ["WindowSwitcher"]
        )
    ],
    targets: [
        .executableTarget(
            name: "WindowSwitcher",
            path: "Sources/WindowSwitcher",
            exclude: [
                "Info.plist",
                "WindowSwitcher.entitlements"
            ],
            resources: [
                .copy("AppIcon.icns"), .copy("DefaultRules.json")
            ]
        ),
        .testTarget(
            name: "WindowSwitcherTests",
            dependencies: ["WindowSwitcher"],
            path: "Tests/WindowSwitcherTests",
            exclude: ["README.md"]
        )
    ]
)

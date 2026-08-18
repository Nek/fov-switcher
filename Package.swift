// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "FoVSwitcher",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "FoVSwitcherCore", targets: ["FoVSwitcherCore"]),
        .executable(name: "fov-switcher-probe", targets: ["FoVSwitcherProbe"]),
        .executable(name: "FoVSwitcher", targets: ["FoVSwitcherApp"])
    ],
    targets: [
        .target(
            name: "FoVSwitcherCore",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "FoVSwitcherProbe",
            dependencies: ["FoVSwitcherCore"]
        ),
        .executableTarget(
            name: "FoVSwitcherApp",
            dependencies: ["FoVSwitcherCore"]
        ),
        .testTarget(
            name: "FoVSwitcherCoreTests",
            dependencies: ["FoVSwitcherCore"]
        )
    ]
)

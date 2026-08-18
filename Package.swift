// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "BrioFoV",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "BrioControl", targets: ["BrioControl"]),
        .executable(name: "brio-fov-probe", targets: ["BrioFoVProbe"]),
        .executable(name: "BrioFoV", targets: ["BrioFoVApp"])
    ],
    targets: [
        .target(
            name: "BrioControl",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "BrioFoVProbe",
            dependencies: ["BrioControl"]
        ),
        .executableTarget(
            name: "BrioFoVApp",
            dependencies: ["BrioControl"]
        ),
        .testTarget(
            name: "BrioControlTests",
            dependencies: ["BrioControl"]
        )
    ]
)

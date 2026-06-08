// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "HyperPilot",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "HyperPilotCore", targets: ["HyperPilotCore"]),
        .executable(name: "HyperPilot", targets: ["HyperPilotApp"]),
        .executable(name: "HyperPilotSelfTest", targets: ["HyperPilotSelfTest"])
    ],
    targets: [
        .target(name: "HyperPilotCore"),
        .executableTarget(
            name: "HyperPilotApp",
            dependencies: ["HyperPilotCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .executableTarget(
            name: "HyperPilotSelfTest",
            dependencies: ["HyperPilotCore"],
            linkerSettings: [
                .linkedFramework("ApplicationServices")
            ]
        ),
        .testTarget(name: "HyperPilotCoreTests", dependencies: ["HyperPilotCore"])
    ]
)

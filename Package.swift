// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "m711flash",
    platforms: [.macOS(.v12)],
    targets: [
        .target(
            name: "HoltekISP",
            linkerSettings: [
                .linkedFramework("IOKit", .when(platforms: [.macOS])),
                .linkedFramework("CoreFoundation", .when(platforms: [.macOS])),
            ]
        ),
        .target(name: "AutoStart"),
        .executableTarget(name: "m711flash", dependencies: ["HoltekISP", "AutoStart"]),
        .testTarget(name: "HoltekISPTests", dependencies: ["HoltekISP"]),
        .testTarget(name: "AutoStartTests", dependencies: ["AutoStart"]),
    ]
)

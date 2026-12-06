// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VideoRefBoard",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "VideoRefBoard", targets: ["VideoRefBoard"])
    ],
    targets: [
        .executableTarget(
            name: "VideoRefBoard",
            path: "Sources/VideoRefBoard",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)

// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "fatMate",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "fatMate", targets: ["fatMate"])
    ],
    targets: [
        .executableTarget(
            name: "fatMate",
            path: "Sources/fatMate",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("WebKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)

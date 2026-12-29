// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DaozaiMac",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "DaozaiCore", targets: ["DaozaiCore"]),
        .executable(name: "Daozai", targets: ["Daozai"])
    ],
    targets: [
        .target(
            name: "DaozaiCore",
            path: "Sources/DaozaiCore"
        ),
        .executableTarget(
            name: "Daozai",
            dependencies: ["DaozaiCore"],
            path: "Sources/Daozai",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("EventKit"),
                .linkedFramework("Network"),
                .linkedFramework("Security"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("Vision"),
                .linkedFramework("PDFKit")
            ]
        ),
        .testTarget(
            name: "DaozaiCoreTests",
            dependencies: ["DaozaiCore"],
            path: "Tests/DaozaiCoreTests"
        )
    ]
)

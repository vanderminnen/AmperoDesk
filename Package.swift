// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AmperoDesk",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "AmperoDesk", targets: ["AmperoDesk"])
    ],
    targets: [
        .executableTarget(
            name: "AmperoDesk",
            path: "Sources/AmperoDesk",
            swiftSettings: [.unsafeFlags(["-parse-as-library"])]
        )
    ]
)

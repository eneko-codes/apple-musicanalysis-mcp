// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "apple-musicanalysis-mcp",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "MusicAnalysisMCPCore"),
        .executableTarget(
            name: "apple-musicanalysis-mcp",
            dependencies: ["MusicAnalysisMCPCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "MusicAnalysisMCPCoreTests", dependencies: ["MusicAnalysisMCPCore"]),
    ]
)

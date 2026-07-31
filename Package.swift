// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "FindIt",
    platforms: [
        .macOS(.v26)
    ],
    targets: [
        .executableTarget(
            name: "FindIt",
            path: "Sources/FindIt",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Quartz"),
                .linkedFramework("FoundationModels")
            ]
        )
    ]
)

// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "MemeHelperKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MemeCore", targets: ["MemeCore"]),
        .library(name: "MemeInfra", targets: ["MemeInfra"]),
        .library(name: "MemeFeatures", targets: ["MemeFeatures"]),
    ],
    targets: [
        .target(name: "MemeCore"),
        .target(
            name: "MemeInfra",
            dependencies: ["MemeCore"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "MemeFeatures",
            dependencies: ["MemeCore"],
            resources: [.process("Resources")]
        ),
        
            .testTarget(
                name: "MemeInfraTests",
                dependencies: ["MemeInfra", "MemeCore"],
                resources: [.process("Resources")]
        )
    ]
)

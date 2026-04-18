// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "somedice",
    platforms: [ .macOS(.v14) ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "Core",
            path: "Sources/Core"
        ),
        .executableTarget(
            name: "somedice",
            dependencies: [
                "Core",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/somedice"
        ),
        .testTarget(
            name: "CoreTests",
            dependencies: [ "Core" ],
            path: "Tests/CoreTests"
        ),
    ]
)

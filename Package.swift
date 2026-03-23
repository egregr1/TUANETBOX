// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VLESSApp",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "VLESSApp", targets: ["VLESSApp"])
    ],
    targets: [
        .executableTarget(
            name: "VLESSApp",
            resources: [
                .copy("Resources")
            ]
        ),
        .testTarget(
            name: "VLESSAppTests",
            dependencies: ["VLESSApp"]
        )
    ]
)

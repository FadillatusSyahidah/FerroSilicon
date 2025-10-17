// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FerroSilicon",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "FerroSiliconApp",
            targets: ["FerroSiliconApp"]
        )
    ],
    targets: [
        .executableTarget(
            name: "FerroSiliconApp",
            path: "Sources/FerroSiliconApp"
        )
    ]
)


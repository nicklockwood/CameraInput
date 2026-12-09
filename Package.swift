// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CameraInput",
    platforms: [
        .macOS(.v12),
        .iOS(.v15),
        .macCatalyst(.v15),
        .tvOS(.v15),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "CameraInput", targets: ["CameraInput"]),
    ],
    targets: [
        .target(name: "CameraInput", path: "Sources"),
        .testTarget(name: "CameraInputTests", dependencies: ["CameraInput"], path: "Tests"),
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyzenKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KeyzenKit", targets: ["KeyzenKit"]),
        .executable(name: "keyzenctl", targets: ["keyzenctl"]),
    ],
    targets: [
        .target(name: "KeyzenKit"),
        .executableTarget(name: "keyzenctl", dependencies: ["KeyzenKit"]),
        .executableTarget(name: "KeyzenApp", dependencies: ["KeyzenKit"]),
        .testTarget(name: "KeyzenKitTests", dependencies: ["KeyzenKit", "KeyzenApp"], resources: [.copy("Fixtures")]),
    ]
)

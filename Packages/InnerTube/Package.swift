// swift-tools-version: 6.2
import PackageDescription

// Unofficial InnerTube (YouTube Music) client, ported from the `innertube`
// Gradle module of Convx (https://github.com/cosmictaserdev-creator/Convx).
// Kept as a standalone package for the same reason Convx keeps it a separate
// module: no UI or persistence knowledge, so it can be tested on its own.
let package = Package(
    name: "InnerTube",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        .library(name: "InnerTube", targets: ["InnerTube"]),
    ],
    targets: [
        .target(name: "InnerTube"),
        .testTarget(name: "InnerTubeTests", dependencies: ["InnerTube"]),
    ]
)

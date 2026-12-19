// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AstraCoach",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [
        .library(name: "AstraCoach", targets: ["AstraCoach"]),
        .executable(name: "astra-coach", targets: ["CLI"])
    ],
    targets: [
        .target(name: "AstraCoach"),
        .executableTarget(name: "CLI", dependencies: ["AstraCoach"]),
        .testTarget(name: "AstraCoachTests", dependencies: ["AstraCoach"])
    ]
)

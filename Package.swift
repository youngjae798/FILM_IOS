// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FilmCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "FilmCore", targets: ["FilmCore"]),
    ],
    targets: [
        .target(name: "FilmCore", resources: [.process("Resources")]),
        .testTarget(name: "FilmCoreTests", dependencies: ["FilmCore"], resources: [.process("Resources")]),
    ]
)

// swift-tools-version: 5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "WysepkaCore"),
    .testTarget(name: "WysepkaCoreTests", dependencies: ["WysepkaCore"]),
]

// The app itself needs AppKit. Leaving it out elsewhere keeps `swift test` usable on Linux.
#if os(macOS)
targets.append(.executableTarget(name: "Wysepka", dependencies: ["WysepkaCore"]))
#endif

let package = Package(
    name: "Wysepka",
    platforms: [.macOS(.v14)],
    targets: targets
)

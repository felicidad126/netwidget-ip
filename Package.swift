// swift-tools-version:5.9
// Hanya untuk menguji logika di Core (`swift test`). Aplikasinya dibuat dari project.yml.
import PackageDescription

let package = Package(
    name: "NetCore",
    targets: [
        .target(name: "NetCore", path: "Core"),
        .testTarget(name: "NetCoreTests", dependencies: ["NetCore"], path: "Tests"),
    ]
)

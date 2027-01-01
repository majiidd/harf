// swift-tools-version:5.9
import PackageDescription

// `make setup` builds libtinyasr.a into vendor/tinyasr before this package can link.
let tinyasrLib = Context.packageDirectory + "/vendor/tinyasr/target/release"

let package = Package(
    name: "Harf",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CTinyASR"),
        .target(
            name: "HarfCore",
            dependencies: ["CTinyASR"],
            linkerSettings: [.unsafeFlags(["-L" + tinyasrLib])]
        ),
        .executableTarget(name: "Harf", dependencies: ["HarfCore"]),
        .testTarget(name: "HarfCoreTests", dependencies: ["HarfCore"], exclude: ["Fixtures"]),
    ]
)

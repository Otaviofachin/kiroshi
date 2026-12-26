// swift-tools-version:6.2
import PackageDescription

var dependencies: [Package.Dependency] = []
var targets: [Target] = [
    .target(name: "KiroshiCore"),
    .testTarget(name: "KiroshiCoreTests", dependencies: ["KiroshiCore"]),
]

// Shells, windows and terminals need macOS; on Linux only the pure core is built and tested.
#if os(macOS)
dependencies.append(.package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.6"))
targets += [
    .target(name: "KiroshiSystem", dependencies: ["KiroshiCore"]),
    .testTarget(name: "KiroshiSystemTests", dependencies: ["KiroshiSystem", "SwiftTerm"]),
    .executableTarget(
        name: "Kiroshi",
        dependencies: ["KiroshiCore", "KiroshiSystem", "SwiftTerm"],
        swiftSettings: [.defaultIsolation(MainActor.self)]
    ),
    .testTarget(name: "KiroshiTests", dependencies: ["Kiroshi"]),
]
#endif

let package = Package(
    name: "Kiroshi",
    platforms: [.macOS(.v14)],
    dependencies: dependencies,
    targets: targets
)

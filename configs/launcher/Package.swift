// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Launcher",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LauncherCore", targets: ["LauncherCore"]),
        .executable(name: "Launcher", targets: ["Launcher"]),
    ],
    dependencies: [
        .package(path: "../design"),
    ],
    targets: [
        .target(name: "LauncherCore"),
        .executableTarget(name: "Launcher", dependencies: [
            "LauncherCore",
            .product(name: "Design", package: "design"),
        ]),
        .testTarget(name: "LauncherCoreTests", dependencies: ["LauncherCore"], exclude: ["Fixtures"]),
    ],
    swiftLanguageModes: [.v5]
)

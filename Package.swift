// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Beth",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Beth", targets: ["Beth"]),
        .executable(name: "BethCLI", targets: ["BethCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.6")
    ],
    targets: [
        .target(name: "BethCore"),
        .executableTarget(
            name: "Beth",
            dependencies: [
                "BethCore",
                .product(name: "SwiftTerm", package: "SwiftTerm"),
            ]
        ),
        .executableTarget(name: "BethCLI", dependencies: ["BethCore"]),
        .testTarget(name: "BethCoreTests", dependencies: ["BethCore"]),
        .testTarget(name: "BethTests", dependencies: ["Beth", "BethCore"]),
    ]
)

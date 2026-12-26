// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KODECore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(name: "KODECore", targets: ["KODECore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.8.0"),
    ],
    targets: [
        .target(
            name: "KODECore",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
            ]
        ),
        .testTarget(
            name: "KODECoreTests",
            dependencies: ["KODECore"]
        ),
    ]
)

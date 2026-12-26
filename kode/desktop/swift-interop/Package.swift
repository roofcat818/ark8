// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KODEInterop",
    dependencies: [
        .package(path: "../../ios/Packages/KODECore"),
    ],
    targets: [
        .executableTarget(
            name: "kode-interop",
            dependencies: [
                .product(name: "KODECore", package: "KODECore"),
            ]
        ),
    ]
)

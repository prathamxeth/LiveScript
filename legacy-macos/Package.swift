// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LiveScript",
    platforms: [
        .macOS(.v15)
    ],

    products: [
        .executable(
            name: "LiveScript",
            targets: ["LiveScript"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "LiveScript",
            dependencies: [],
            path: "Sources/LiveScript",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist"
                ])
            ]
        )
    ]
)

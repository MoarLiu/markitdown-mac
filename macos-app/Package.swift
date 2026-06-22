// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MarkItDownMac",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MarkItDownMac", targets: ["MarkItDownMac"])
    ],
    targets: [
        .executableTarget(
            name: "MarkItDownMac",
            path: "Sources/MarkItDownMac"
        )
    ]
)

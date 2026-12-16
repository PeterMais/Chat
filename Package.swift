// swift-tools-version: 5.8

import PackageDescription

let package = Package(
    name: "AIChat",
    platforms: [
        .iOS("16.0")
    ],
    products: [
        .iOSApplication(
            name: "AIChat",
            targets: ["AIChat"],
            displayName: "AI Chat",
            teamIdentifier: "XXXXXXXXXX",
            appIcon: .placeholder(icon: .message),
            supportedFamilies: [.pad, .phone],
            accessories: []
        )
    ],
    targets: [
        .executableTarget(
            name: "AIChat",
            path: "Sources/AIChat"
        )
    ]
)

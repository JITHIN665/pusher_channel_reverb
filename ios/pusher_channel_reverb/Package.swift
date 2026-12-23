// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "pusher_channel_reverb",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "pusher-channel-reverb", targets: ["pusher_channel_reverb"])
    ],
    dependencies: [
        .package(url: "https://github.com/pusher/pusher-websocket-swift.git", .upToNextMinor(from: "10.1.10"))
    ],
    targets: [
        .target(
            name: "pusher_channel_reverb",
            dependencies: [
                .product(name: "PusherSwift", package: "pusher-websocket-swift")
            ]
        )
    ]
)

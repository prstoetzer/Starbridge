// swift-tools-version:5.9
//
// Starbridge — a starship tactical combat simulator for macOS.
//
// Build the app bundle with ./build-app.sh, or open this folder in Xcode
// (File ▸ Open… ▸ Package.swift) and run the "Starbridge" scheme.

import PackageDescription

let package = Package(
    name: "Starbridge",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Starbridge", targets: ["Starbridge"])
    ],
    targets: [
        .executableTarget(
            name: "Starbridge",
            path: "Sources/Starbridge"
        )
    ]
)

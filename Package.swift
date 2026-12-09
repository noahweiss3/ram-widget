// swift-tools-version:6.0
import PackageDescription

// RAMDeck is split in two so that everything testable builds on any platform:
//   - RAMCore:    pure Swift, no Foundation, no Darwin. Grouping, ranking, maths, formatting.
//   - RAMDeckApp: the macOS widget (AppKit + SwiftUI). Every file is wrapped in `#if os(macOS)`,
//                 so on Linux it compiles to a tiny stub that prints a message.
let package = Package(
    name: "RAMDeck",
    platforms: [
        // SMAppService (Launch at Login) and NSHostingView sizing options need macOS 13.
        .macOS(.v13)
    ],
    products: [
        .library(name: "RAMCore", targets: ["RAMCore"]),
        .executable(name: "RAMDeck", targets: ["RAMDeckApp"]),
    ],
    targets: [
        .target(name: "RAMCore"),
        .executableTarget(
            name: "RAMDeckApp",
            dependencies: ["RAMCore"]
        ),
        .testTarget(
            name: "RAMCoreTests",
            dependencies: ["RAMCore"]
        ),
        .testTarget(
            name: "RAMDeckAppTests",
            dependencies: ["RAMDeckApp"]
        ),
    ],
    // Swift 5 language mode keeps the AppKit glue free of strict-concurrency
    // churn across SDK versions. RAMCore is Sendable-clean regardless.
    swiftLanguageModes: [.v5]
)

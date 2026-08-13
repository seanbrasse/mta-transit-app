// swift-tools-version:6.0
import PackageDescription

// TransitCore is the platform-neutral engine of the app: MTA feed clients,
// catchability math, arrive-by planning, and weather advice. It builds and
// tests on Linux (`swift test`) so the logic can be developed anywhere; the
// SwiftUI app shell in ios/ is a thin layer over this package.
let package = Package(
    name: "TransitCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TransitCore", targets: ["TransitCore"])
    ],
    targets: [
        .target(name: "TransitCore"),
        .testTarget(
            name: "TransitCoreTests",
            dependencies: ["TransitCore"],
            resources: [.process("Fixtures")]
        ),
    ]
)

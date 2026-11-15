// swift-tools-version:5.9
import PackageDescription

// The app itself is built from WeightAndWatt.xcodeproj. This manifest exists so the
// Foundation-only code in WeightAndWatt/Core (the maintenance math, day bucketing, unit
// conversion) can be tested with `swift test` on any Mac, without a simulator.
// The same test files also run inside the app's unit-test target.
let package = Package(
    name: "WeightAndWatt",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "WeightAndWatt", path: "WeightAndWatt/Core"),
        .testTarget(name: "WeightAndWattTests", dependencies: ["WeightAndWatt"], path: "WeightAndWattTests"),
    ]
)

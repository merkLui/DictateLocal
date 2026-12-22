// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "cohere-metal",
    platforms: [.macOS("15.0")],
    products: [.library(name: "CohereMetal", targets: ["CohereMetal"])],
    targets: [
        .target(name: "CohereMetal", resources: [.copy("Kernels.metal"), .copy("Alignment.metal")])
    ],
    swiftLanguageModes: [.v5]
)

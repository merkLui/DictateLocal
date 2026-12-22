// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DictateLocal",
    platforms: [.macOS("26.0")],
    dependencies: [
        // Pinned on purpose: the ports of the speech models are new and their APIs are still moving.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", revision: "7e73ea3099706a21cf06e478c4440d1e9cdd0830"),
        // Its FoundationModels integration needs macOS 27, so that trait stays off.
        .package(url: "https://github.com/ml-explore/mlx-swift-lm.git", exact: "3.33.0", traits: []),
        // Runs the large Cohere model on the GPU. A copy, for the reason its README gives.
        .package(path: "Vendor/cohere-metal")
    ],
    targets: [
        .target(
            name: "DictateCore",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "CohereMetal", package: "cohere-metal"),
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm")
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "DictateLocal",
            dependencies: ["DictateCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Maintainer tool: streams audio files through the models and benchmarks the cleanup.
        .executableTarget(
            name: "DictateBench",
            dependencies: ["DictateCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "DictateCoreTests",
            dependencies: ["DictateCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)

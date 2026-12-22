import AVFoundation
import CohereMetal
import FluidAudio
import Foundation

/// The large Cohere Transcribe 2.0 works like Nano: it collects the audio and decodes it once on release.
/// It runs on the GPU through cohere-metal, because its Core ML version is about seven times slower.
public actor CohereLargeTranscriber: SpeechTranscriber {
    /// An 8-bit export for cohere-metal; Cohere only publishes the original weights.
    static let files = HuggingFaceFiles(repo: "cserb/cohere-transcribe-2.0-metal", revision: "8e3d79bacf991a494d5fa039edcf1b4beafeb391",
                                        small: ["index.json", "vocab.json", "LICENSE"], weights: "weights.bin")
    private static let sampleRate = 16_000

    private let converter = AudioConverter()
    private var engine: Engine?
    private var loadTask: Task<Engine, Error>?
    private var samples: [Float] = []
    private var isUnloaded = false

    public init() {}

    public func prepare(onDownload: (@Sendable (Double) -> Void)?) async throws {
        guard !isUnloaded else { throw CancellationError() }
        let task = loadTask ?? Task.detached {
            if !SpeechModel.cohereLarge.isInstalled {
                try await SpeechModel.cohereLarge.download(onProgress: onDownload)
            }
            try Task.checkCancellation()
            let engine = try Engine(folder: SpeechModel.cohereLarge.folder)
            // The first run reads the weights from disk, which would otherwise delay the first dictation.
            try engine.keepWarm()
            return engine
        }
        loadTask = task

        do {
            let loaded = try await task.value
            guard !isUnloaded else { throw CancellationError() }
            engine = loaded
        } catch {
            loadTask = nil
            throw error
        }
    }

    public func append(_ buffer: AVAudioPCMBuffer) async throws {
        samples.append(contentsOf: try converter.resampleBuffer(buffer))
    }

    public func partialTranscript() async -> String {
        ""
    }

    public func finish() async throws -> String {
        guard samples.count >= Self.sampleRate / 4 else { return "" }
        guard let engine else { throw CancellationError() }
        return try engine.transcribe(samples, mode: .verbatim, language: "de").text
    }

    public func reset() async throws {
        samples.removeAll()
    }

    public func unload() async {
        isUnloaded = true
        let task = loadTask
        loadTask = nil

        task?.cancel()
        _ = try? await task?.value
        engine = nil
    }
}

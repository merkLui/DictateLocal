import AVFoundation
import Foundation
import FluidAudio

/// Cohere Transcribe 2.0 Nano collects the audio like Parakeet Ultra and hands out the text once on release.
/// In long dictations it decodes each full window while the user still speaks. It uses the German prompt;
/// English words and sentences in between still come out right, and short dictations are more accurate than
/// with language detection.
public actor CohereNanoTranscriber: SpeechTranscriber {
    static let repo = Repo.cohereTranscribe2NanoCoreml
    /// The download without the word timestamp model, which the app does not use.
    static let variant = "base"
    private static let sampleRate = 16_000
    /// The most windows one recording keeps for `finish`, about 16 minutes. The rest is decoded on release.
    private static let maxDecodedWindows = 32

    private let pipeline = CoherePipeline()
    private let converter = AudioConverter()
    private var models: CoherePipeline.LoadedModels?
    private var loadTask: Task<CoherePipeline.LoadedModels, Error>?
    private var samples: [Float] = []
    private var decodedWindows = 0
    private var decoded = CohereWindowReuseContext(maximumEntries: maxDecodedWindows)
    private var isUnloaded = false

    public init() {}

    public func prepare(onDownload: (@Sendable (Double) -> Void)?) async throws {
        guard !isUnloaded else { throw CancellationError() }
        let task = loadTask ?? Task {
            do {
                // Loading first keeps an installed model usable without a network.
                return try await Self.loadFromDisk()
            } catch {
                try Task.checkCancellation()
                try await SpeechModel.cohereNano.download(onProgress: onDownload)
                return try await Self.loadFromDisk()
            }
        }
        loadTask = task

        do {
            let loaded = try await task.value
            guard !isUnloaded else { throw CancellationError() }
            models = loaded
        } catch {
            loadTask = nil
            throw error
        }
    }

    private static func loadFromDisk() async throws -> CoherePipeline.LoadedModels {
        let folder = SpeechModel.cohereNano.folder.appendingPathComponent("q8", isDirectory: true)
        return try await CoherePipeline.loadModels(encoderDir: folder, decoderDir: folder, vocabDir: folder,
                                                   model: .transcribe2Nano, wordTimestamps: false)
    }

    public func append(_ buffer: AVAudioPCMBuffer) async throws {
        samples.append(contentsOf: try converter.resampleBuffer(buffer))
        await decodeFullWindows()
    }

    /// `finish` cuts the whole recording into the same windows and takes over those with identical audio,
    /// so the text is the same as without this. A window that fails here is simply decoded there.
    private func decodeFullWindows() async {
        let full = min(Self.fullWindows(in: samples.count), Self.maxDecodedWindows)
        guard let models, full > decodedWindows else { return }
        decodedWindows = full
        _ = try? await transcribe(Array(samples.prefix(Self.end(ofWindow: full))), with: models)
    }

    /// Windows of 35 seconds start every 30 seconds.
    static func fullWindows(in sampleCount: Int) -> Int {
        guard sampleCount >= end(ofWindow: 1) else { return 0 }
        return (sampleCount - end(ofWindow: 1)) / (Int(CohereAsrConfig.chunkHopSeconds) * sampleRate) + 1
    }

    private static func end(ofWindow number: Int) -> Int {
        (Int(CohereAsrConfig.maxAudioSeconds) + (number - 1) * Int(CohereAsrConfig.chunkHopSeconds)) * sampleRate
    }

    public func partialTranscript() async -> String {
        ""
    }

    public func finish() async throws -> String {
        guard samples.count >= Self.sampleRate / 4 else { return "" }
        guard let models else { throw CancellationError() }
        return try await transcribe(samples, with: models)
    }

    private func transcribe(_ audio: [Float], with models: CoherePipeline.LoadedModels) async throws -> String {
        // Two windows at a time keep the Neural Engine busy; a third gains nothing.
        try await pipeline.transcribeLong(audio: audio, models: models, language: .german, transcriptMode: .verbatim,
                                          skipSilentWindows: true, maxConcurrency: 2, reuse: decoded).text
    }

    public func reset() async throws {
        samples.removeAll()
        decodedWindows = 0
        decoded = CohereWindowReuseContext(maximumEntries: Self.maxDecodedWindows)
    }

    public func unload() async {
        isUnloaded = true
        let task = loadTask
        loadTask = nil

        task?.cancel()
        _ = try? await task?.value
        models = nil
    }
}

import AVFoundation
import Foundation
import FluidAudio

/// Cohere Transcribe 2.0 Nano works like Parakeet Ultra: it collects the audio and decodes it once on
/// release. It uses the German prompt; English words and sentences in between still come out right, and
/// short dictations are more accurate than with language detection.
public actor CohereNanoTranscriber: SpeechTranscriber {
    static let repo = Repo.cohereTranscribe2NanoCoreml
    /// The download without the word timestamp model, which the app does not use.
    static let variant = "base"
    private static let sampleRate = 16_000

    private let pipeline = CoherePipeline()
    private let converter = AudioConverter()
    private var models: CoherePipeline.LoadedModels?
    private var loadTask: Task<CoherePipeline.LoadedModels, Error>?
    private var samples: [Float] = []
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
    }

    public func partialTranscript() async -> String {
        ""
    }

    public func finish() async throws -> String {
        guard samples.count >= Self.sampleRate / 4 else { return "" }
        guard let models else { throw CancellationError() }
        // Beyond 35 seconds the audio is split into windows. Two at a time keep the Neural Engine busy; a third gains nothing.
        return try await pipeline.transcribeLong(audio: samples, models: models, language: .german, transcriptMode: .verbatim,
                                                 skipSilentWindows: true, maxConcurrency: 2).text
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
        models = nil
    }
}

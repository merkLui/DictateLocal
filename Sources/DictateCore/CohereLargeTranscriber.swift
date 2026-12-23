import AVFoundation
import CohereMetal
import FluidAudio
import Foundation

/// The large Cohere Transcribe 2.0 works like Nano: the text comes out once, on release. The engine cuts long audio into
/// chunks of up to 35 seconds anyway, so each one is decoded as soon as its end is certain, while the user still speaks.
/// It runs on the GPU through cohere-metal, because its Core ML version is about seven times slower.
public actor CohereLargeTranscriber: SpeechTranscriber {
    /// An 8-bit export for cohere-metal; Cohere only publishes the original weights.
    static let files = HuggingFaceFiles(repo: "cserb/cohere-transcribe-2.0-metal", revision: "8e3d79bacf991a494d5fa039edcf1b4beafeb391",
                                        small: ["index.json", "vocab.json", "LICENSE"], weights: "weights.bin")
    private static let sampleRate = 16_000
    /// Once a second keeps the weights in memory. With longer gaps macOS had already dropped some of them again.
    private static let warmInterval: TimeInterval = 1

    private let converter = AudioConverter()
    private var engine: Engine?
    private var loadTask: Task<Engine, Error>?
    /// The audio after the chunks in `decoded`.
    private var samples: [Float] = []
    private var decoded: [String] = []
    private var decodesEarly = true
    private var lastRun = Date.distantPast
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
        decodeFirstChunk()
        keepWarm()
    }

    /// The cuts are the ones `finish` would make in the whole recording, so the text is the same as without this.
    /// After an error the audio stays in `samples`, and `finish` decodes it.
    private func decodeFirstChunk() {
        guard decodesEarly, let engine, let length = engine.firstChunk(of: samples) else { return }
        do {
            decoded.append(try transcribe(Array(samples.prefix(length)), with: engine))
            samples.removeFirst(length)
        } catch {
            decodesEarly = false
        }
    }

    /// macOS drops the weights from memory within seconds of idling, and reading them back takes up to a second.
    /// Doing that while the user speaks means the last chunk does not have to wait for it.
    private func keepWarm() {
        guard let engine, Date().timeIntervalSince(lastRun) >= Self.warmInterval else { return }
        try? engine.keepWarm()
        lastRun = Date()
    }

    public func partialTranscript() async -> String {
        ""
    }

    public func finish() async throws -> String {
        guard !decoded.isEmpty || samples.count >= Self.sampleRate / 4 else { return "" }
        guard let engine else { throw CancellationError() }
        let texts = decoded + [try transcribe(samples, with: engine)]
        return texts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func transcribe(_ audio: [Float], with engine: Engine) throws -> String {
        defer { lastRun = Date() }
        return try engine.transcribe(audio, mode: .verbatim, language: "de").text
    }

    public func reset() async throws {
        samples.removeAll()
        decoded.removeAll()
        decodesEarly = true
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

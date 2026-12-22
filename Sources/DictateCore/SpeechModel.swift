import FluidAudio
import Foundation

/// The speech models the app offers. Only the selected one stays in memory.
public enum SpeechModel: String, CaseIterable, Identifiable {
    case nemotron
    case cohereNano
    case cohereLarge
    case parakeetUltra

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .nemotron:      return "NVIDIA Nemotron"
        case .cohereNano:    return "Cohere Transcribe Nano"
        case .cohereLarge:   return "Cohere Transcribe Large"
        case .parakeetUltra: return "Parakeet Ultra"
        }
    }

    /// Whether text appears at the cursor during speech, or only once at the end.
    public var typesLive: Bool { self == .nemotron }

    public func makeTranscriber() -> SpeechTranscriber {
        switch self {
        case .nemotron:      return NemotronTranscriber()
        case .cohereNano:    return CohereNanoTranscriber()
        case .cohereLarge:   return CohereLargeTranscriber()
        case .parakeetUltra: return ParakeetUltraTranscriber()
        }
    }

    private static var modelsDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("FluidAudio/Models", isDirectory: true)
    }

    var folder: URL {
        switch self {
        case .nemotron:      return Self.modelsDirectory.appendingPathComponent("nemotron-labs-unified-asr", isDirectory: true)
        case .cohereNano:    return Self.modelsDirectory.appendingPathComponent("cohere-transcribe-2.0-nano", isDirectory: true)
        case .cohereLarge:   return Self.modelsDirectory.appendingPathComponent("cohere-transcribe-2.0-metal", isDirectory: true)
        case .parakeetUltra: return Self.modelsDirectory.appendingPathComponent("parakeet-ultra", isDirectory: true)
        }
    }

    /// Fetches the files without loading the model, so memory only ever holds the selected one.
    public func download(to directory: URL? = nil, onProgress: (@Sendable (Double) -> Void)? = nil) async throws {
        let repo: Repo
        let files: Set<String>
        var variant: String?
        switch self {
        case .nemotron:
            repo = NemotronTranscriber.config.family.repo
            files = NemotronTranscriber.requiredFiles
        case .cohereNano:
            repo = CohereNanoTranscriber.repo
            files = []
            variant = CohereNanoTranscriber.variant
        case .cohereLarge:
            let folder = directory?.appendingPathComponent(self.folder.lastPathComponent, isDirectory: true) ?? self.folder
            try await CohereLargeTranscriber.files.download(to: folder, onProgress: onProgress)
            return
        case .parakeetUltra:
            repo = .parakeetUltra
            files = []
        }
        try await ModelHub.download(repo, to: directory ?? Self.modelsDirectory, variant: variant, additionalModelNames: files) { progress in
            if case .downloading = progress.phase {
                onProgress?(progress.fractionCompleted)
            }
        }
    }

    public var isInstalled: Bool {
        let encoder: String
        switch self {
        case .nemotron:      encoder = "coreml/nemotron_unified_encoder_streaming_70_13_13_int8.mlmodelc"
        case .cohereNano:    encoder = "q8/cohere_encoder_v3.mlmodelc"
        case .cohereLarge:   encoder = "weights.bin"
        case .parakeetUltra: encoder = "Encoder.mlmodelc"
        }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent(encoder).path)
    }

    public func uninstall() throws {
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }
}

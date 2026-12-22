import Foundation
import MLX
import MLXLLM
import MLXLMCommon

/// Enconvo Tidy 1, a Qwen3-0.6B fine-tune for dictated text, running through MLX.
/// It loads when dictation starts and leaves memory after five idle minutes.
public actor TidyCleanup {
    private static let files = HuggingFaceFiles(repo: "enconvo/tidy-1-mlx", revision: "bbed44a696a08b00162dc711b88f76541beff86c",
                                                small: ["config.json", "tokenizer.json", "LICENSE", "NOTICE"], weights: "model.safetensors")
    private static let endTokens: Set<Int> = [65514, 65516]
    private static let idleSeconds: UInt64 = 300
    /// Sentences are cleaned in groups, so one rejected result only costs that group.
    private static let wordsPerChunk = 60

    private static var modelsDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("DictateLocal/Models", isDirectory: true)
    }

    private static var folder: URL { modelsDirectory.appendingPathComponent("tidy-1-mlx", isDirectory: true) }
    /// The cleanup model up to version 0.2.0.
    private static var spokenlyFolder: URL { modelsDirectory.appendingPathComponent("spokenly-cleanup-1-4bit", isDirectory: true) }

    private var container: ModelContainer?
    private var loading: Task<ModelContainer, Error>?
    private var idleTimer: Task<Void, Never>?
    /// Keeps its model in memory until it has stopped, even after a time limit or an unload.
    private var generation: Task<String, Error>?

    public init() {}

    public nonisolated static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("model.safetensors").path)
    }

    public func install(onProgress: (@Sendable (Double) -> Void)? = nil) async throws {
        guard !Self.isInstalled else { return }
        try await Self.files.download(to: Self.folder, onProgress: onProgress)
    }

    /// Whether the previous model is still there, because Tidy has not replaced it yet.
    public nonisolated static var hasSpokenly: Bool {
        FileManager.default.fileExists(atPath: spokenlyFolder.path)
    }

    public nonisolated static func removeSpokenly() {
        try? FileManager.default.removeItem(at: spokenlyFolder)
    }

    public func uninstall() async throws {
        await unload()
        if FileManager.default.fileExists(atPath: Self.folder.path) {
            try FileManager.default.removeItem(at: Self.folder)
        }
    }

    /// Called when dictation starts, so the model is ready by the time the key is released.
    public func prepare() async {
        _ = try? await loadedContainer()
    }

    public func unload() async {
        idleTimer?.cancel()
        idleTimer = nil
        generation?.cancel()
        _ = try? await generation?.value
        _ = try? await loading?.value
        loading = nil
        container = nil
        Self.freeMemory()
    }

    /// MLX keeps freed buffers for reuse, so they only go back to the system with its cache limit at zero.
    private static func freeMemory() {
        let limit = Memory.cacheLimit
        Memory.cacheLimit = 0
        Memory.clearCache()
        Memory.cacheLimit = limit
    }

    /// Returns the cleaned text, or the original if the model fails or takes longer than the timeout.
    public nonisolated func polish(_ text: String, timeout: TimeInterval) async -> String {
        // MLX generated about three times slower at user-initiated priority in our measurements.
        let work = Task.detached(priority: .medium) { [self] in try await clean(text) }
        let answer = OnceAnswer()
        return await withCheckedContinuation { continuation in
            answer.continuation = continuation
            Task.detached(priority: .medium) {
                answer.give((try? await work.value) ?? text)
            }
            // Generation only stops between tokens, so dictation does not wait for it to notice.
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                work.cancel()
                answer.give(text)
            }
        }
    }

    /// Anything the guard rejects stays as it was spoken.
    public func clean(_ text: String) async throws -> String {
        _ = try? await generation?.value
        let model = try await loadedContainer()
        let task = Task {
            var result: [String] = []
            for chunk in Self.chunks(of: text) {
                try Task.checkCancellation()
                let cleaned = try await Self.generate(chunk, with: model)
                result.append(CleanupGuard.accepts(source: chunk, output: cleaned) ? cleaned : chunk)
            }
            return result.joined(separator: " ")
        }
        generation = task
        defer { restartIdleTimer() }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func loadedContainer() async throws -> ModelContainer {
        defer { restartIdleTimer() }
        if let container { return container }
        // A model on its way out has to be gone first, so two are never in memory together.
        _ = try? await generation?.value
        if let container { return container }
        let task = loading ?? Task {
            Memory.cacheLimit = 64 * 1024 * 1024
            let loaded = try await loadModelContainer(from: Self.folder, using: BPELoader())
            // The first generation after an app start also prepares the GPU, so it happens while the user still speaks.
            _ = try? await Self.generate("Hallo.", with: loaded)
            return loaded
        }
        loading = task
        defer { loading = nil }
        let loaded = try await task.value
        container = loaded
        return loaded
    }

    private func restartIdleTimer() {
        idleTimer?.cancel()
        idleTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.idleSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.unload()
        }
    }

    private static func chunks(of text: String) -> [String] {
        var chunks: [String] = []
        var current: [String] = []
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .localized]) { sentence, _, _, _ in
            guard let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty else { return }
            let words = sentence.split(separator: " ").count
            if count + words > wordsPerChunk, !current.isEmpty {
                chunks.append(current.joined(separator: " "))
                current = []
                count = 0
            }
            current.append(sentence)
            count += words
        }
        if !current.isEmpty { chunks.append(current.joined(separator: " ")) }
        return chunks
    }

    private static func generate(_ text: String, with model: ModelContainer) async throws -> String {
        try await model.perform { (context: ModelContext) in
            let prompt = context.tokenizer.encode(text: "text: \(text)\nout:", addSpecialTokens: false)
            let parameters = GenerateParameters(maxTokens: prompt.count * 2 + 32, temperature: 0)
            let iterator = try TokenIterator(input: LMInput(tokens: MLXArray(prompt)), model: context.model, parameters: parameters)
            var tokens: [Int] = []
            for token in iterator {
                if endTokens.contains(token) { break }
                try Task.checkCancellation()
                tokens.append(token)
            }
            return context.tokenizer.decode(tokenIds: tokens, skipSpecialTokens: true)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

/// Whichever finishes first answers: the cleaned text or the time limit.
private final class OnceAnswer: @unchecked Sendable {
    private let lock = NSLock()
    var continuation: CheckedContinuation<String, Never>?

    func give(_ text: String) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: text)
    }
}

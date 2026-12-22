import Foundation

/// The files of one model on Hugging Face, for models FluidAudio does not download. The revision is
/// pinned, so an app version always gets the files it was tested with.
struct HuggingFaceFiles {
    let repo: String
    let revision: String
    let small: [String]
    /// The one large file, whose download the progress covers.
    let weights: String

    /// Moves into place in one step, so an interrupted download never counts as installed.
    func download(to folder: URL, onProgress: (@Sendable (Double) -> Void)?) async throws {
        let manager = FileManager.default
        let download = manager.temporaryDirectory.appendingPathComponent("model-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: download, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: download) }

        for file in small {
            try await fetch(file, to: download, onProgress: nil)
        }
        try await fetch(weights, to: download, onProgress: onProgress)

        try manager.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? manager.removeItem(at: folder)
        try manager.moveItem(at: download, to: folder)
    }

    private func fetch(_ file: String, to folder: URL, onProgress: (@Sendable (Double) -> Void)?) async throws {
        guard let url = URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(file)") else { throw URLError(.badURL) }
        let delegate = DownloadProgress(onProgress: onProgress)
        let (location, response) = try await URLSession.shared.download(from: url, delegate: delegate)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try FileManager.default.moveItem(at: location, to: folder.appendingPathComponent(file))
    }
}

private final class DownloadProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: (@Sendable (Double) -> Void)?

    init(onProgress: (@Sendable (Double) -> Void)?) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}

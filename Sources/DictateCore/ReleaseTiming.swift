import Foundation

/// How long the user waited for the text after releasing the shortcut.
/// It holds times only, so its log line can never contain dictated text.
public struct ReleaseTiming {
    public let releasedAt: TimeInterval
    public var recordingEndedAt: TimeInterval?
    public var textReadyAt: TimeInterval?
    /// When the target app read the pasted text. Nil if it was typed or never read.
    public var textReadAt: TimeInterval?

    public init(releasedAt: TimeInterval) {
        self.releasedAt = releasedAt
    }

    /// Seconds since the release, only for the steps that were reached.
    public var logFields: [String: String] {
        ["recordingEndedAfter": recordingEndedAt, "textReadyAfter": textReadyAt, "textReadAfter": textReadAt]
            .compactMapValues { $0.map { String(format: "%.3f", $0 - releasedAt) } }
    }
}

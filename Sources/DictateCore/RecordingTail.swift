import Foundation

/// Decides when a released recording may end. The last word is often still being spoken while the key goes up,
/// so the microphone stays open until the speaker is silent. Whenever that cannot be told for sure,
/// `canStop` stays false and the recording ends after `limit`.
public struct RecordingTail {
    /// The longest time the microphone stays open after the release.
    public static let limit: TimeInterval = 0.4

    /// 10 ms, short enough to notice the burst of a final "t".
    private static let frameLength = 160
    /// 150 ms, because the gap before a final "t" can last 80 ms or more.
    private static let silentFramesNeeded = 15
    /// With less than a second of audio, the loudness of speech and room is a guess.
    private static let framesNeeded = 100
    private static let quietestLevel: Float = -100
    /// Speech below this is so quiet that its endings vanish in the noise of the microphone.
    private static let quietestSpeech = -50
    /// Room noise rises and falls by several dB from frame to frame.
    private static let silenceAboveBackground = 8
    /// Soft endings such as "-en" are not much louder than this. If the background is, it could hide one.
    private static let silenceBelowSpeech = 25
    /// A high-pass at 200 Hz. Rumble makes the level of a room fluctuate, and a faint final "t" has no low tones.
    private static let highPass: Float = 0.9245

    private var lastSample: Float = 0
    private var lastFiltered: Float = 0
    /// Filtered samples that do not fill a frame yet.
    private var pending: [Float] = []
    /// The level of the last frames in dB.
    private var recentLevels: [Int] = []
    /// How many frames of the whole recording had each level, from `quietestLevel` to 0 dB.
    private var levelCounts = [Int](repeating: 0, count: 101)
    private var frameCount = 0
    private var capturedUntil: TimeInterval?
    private var releasedAt: TimeInterval?

    public init() {}

    /// - Parameters:
    ///   - samples: mono audio at 16 kHz.
    ///   - capturedUntil: when the microphone heard the last sample, on the clock of `release(at:)`.
    ///     Buffers arrive later than that. Nil if unknown.
    public mutating func append(_ samples: [Float], capturedUntil: TimeInterval?) {
        self.capturedUntil = capturedUntil
        for sample in samples {
            lastFiltered = Self.highPass * (lastFiltered + sample - lastSample)
            lastSample = sample
            pending.append(lastFiltered)
        }
        var start = 0
        while pending.count - start >= Self.frameLength {
            let level = Self.level(of: pending[start ..< start + Self.frameLength])
            levelCounts[level - Int(Self.quietestLevel)] += 1
            recentLevels.append(level)
            frameCount += 1
            start += Self.frameLength
        }
        pending.removeFirst(start)
        recentLevels.removeFirst(max(0, recentLevels.count - Self.silentFramesNeeded))
    }

    public mutating func release(at time: TimeInterval) {
        releasedAt = time
    }

    /// Whether everything up to the release has arrived and the last 150 ms of the audio are silent.
    public var canStop: Bool {
        guard let releasedAt, let capturedUntil, capturedUntil >= releasedAt,
              frameCount >= Self.framesNeeded else { return false }
        let background = level(atPercentile: 5)
        let speech = level(atPercentile: 95)
        let silence = min(background + Self.silenceAboveBackground, speech - Self.silenceBelowSpeech)
        guard speech >= Self.quietestSpeech, silence >= background else { return false }

        return recentLevels.allSatisfy { $0 <= silence }
            && (pending.isEmpty || Self.level(of: pending[...]) <= silence)
    }

    private func level(atPercentile percentile: Int) -> Int {
        var remaining = frameCount * percentile / 100
        for (index, count) in levelCounts.enumerated() {
            remaining -= count
            if remaining < 0 { return index + Int(Self.quietestLevel) }
        }
        return 0
    }

    private static func level(of samples: ArraySlice<Float>) -> Int {
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)
        // `max` also turns the minus infinity of digital silence into a number.
        return Int(min(0, max(quietestLevel, 10 * log10(power))).rounded())
    }
}

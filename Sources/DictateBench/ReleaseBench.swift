import AVFoundation
import DictateCore
import FluidAudio
import Foundation

enum TailRule: String, CaseIterable {
    /// What the app does: end at silence, at the latest after 0.4 s.
    case silence
    /// Always 0.4 s, for comparison.
    case fixed
}

/// Plays a file like a microphone and measures the wait from the release until the text is ready.
/// The pause before pasting is not included.
func benchRelease(path: String, released: Double, rules: [TailRule], runs: Int, model: SpeechModel) async throws {
    let samples = try AudioConverter().resampleAudioFile(URL(fileURLWithPath: path))
    guard Double(samples.count) / 16_000 >= released + RecordingTail.limit else {
        print("The file must go on for at least \(RecordingTail.limit) s after the release")
        exit(1)
    }
    let transcriber = model.makeTranscriber()
    try await transcriber.prepare()
    // The first decoding is slower and would only burden the rule that happens to come first.
    _ = try await playAndRelease(samples, released: released, rule: .fixed, transcriber: transcriber)

    var waits: [TailRule: [Double]] = [:]
    for _ in 0..<runs {
        for rule in rules {
            let (tail, wait, text) = try await playAndRelease(samples, released: released, rule: rule, transcriber: transcriber)
            waits[rule, default: []].append(wait)
            print(String(format: "%@\ttail=%.3f\ttextReady=%.3f\t%@", rule.rawValue, tail, wait, text))
        }
    }
    for rule in rules {
        let sorted = waits[rule, default: []].sorted()
        let median = (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        print(String(format: "SUMMARY %@ runs=%d median=%.3f slowest=%.3f", rule.rawValue, sorted.count, median, sorted[sorted.count - 1]))
    }
}

/// Seconds from the release until the recording ended and until the text was ready.
private func playAndRelease(_ samples: [Float], released: Double, rule: TailRule, transcriber: SpeechTranscriber) async throws -> (tail: Double, wait: Double, text: String) {
    // The microphone tap delivers 100 ms at a time, and each buffer a little after its last sample.
    let bufferLength = 1_600
    let delay = 0.02

    let session = DictationSession(transcriber: transcriber) { _ in }
    let start = ProcessInfo.processInfo.systemUptime
    func sleep(until time: Double) async throws {
        let wait = start + time - ProcessInfo.processInfo.systemUptime
        if wait > 0 { try await Task.sleep(for: .seconds(wait), tolerance: .zero) }
    }

    var tail = RecordingTail()
    tail.release(at: released)
    let deadline = released + RecordingTail.limit
    var sent = 0
    while sent + bufferLength <= samples.count {
        let end = sent + bufferLength
        let capturedUntil = Double(end) / 16_000
        guard capturedUntil + delay <= deadline else { break }
        try await sleep(until: capturedUntil + delay)
        let chunk = Array(samples[sent..<end])
        session.append(try buffer(of: chunk))
        sent = end
        tail.append(chunk, capturedUntil: capturedUntil)
        if rule == .silence, tail.canStop { break }
    }
    if rule == .fixed || !tail.canStop { try await sleep(until: deadline) }

    let ended = ProcessInfo.processInfo.systemUptime - start
    let text = try await session.finish()
    return (ended - released, ProcessInfo.processInfo.systemUptime - start - released, text)
}

private func buffer(of samples: [Float]) throws -> AVAudioPCMBuffer {
    guard let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
          let channel = buffer.floatChannelData?[0] else { throw CocoaError(.featureUnsupported) }
    channel.update(from: samples, count: samples.count)
    buffer.frameLength = AVAudioFrameCount(samples.count)
    return buffer
}

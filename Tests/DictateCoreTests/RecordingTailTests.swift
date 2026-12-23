@testable import DictateCore
import Foundation
import Testing

@Suite("Recording tail")
struct RecordingTailTests {
    @Test("Ends with the audio of the release when the speaker is already silent")
    func alreadySilent() {
        #expect(tail(speech(2) + room(0.3), room(0.6)) == 0)
    }

    @Test("Waits for 150 ms of silence while the speaker is still talking")
    func stillSpeaking() {
        let seconds = tail(speech(2), speech(0.1) + room(0.6)) ?? 0
        // The filter may ring for one frame.
        #expect((0.25...0.26).contains(seconds))
    }

    @Test("Keeps the whole tail for a word that ends too late for 150 ms of silence")
    func speaksUntilTheEnd() {
        #expect(tail(speech(2), speech(0.35) + room(0.6)) == nil)
    }

    @Test("Does not end in the short gap before a final t")
    func shortGap() {
        let ending = room(0.08) + speech(0.03, level: 0.01)
        #expect(tail(speech(2), ending + room(0.6)) == 0.26)
        #expect(tail(speech(2) + room(0.05), room(0.03) + speech(0.03, level: 0.01) + room(0.6)) == 0.21)
    }

    @Test("Keeps the whole tail in background noise", arguments: [0.01, 0.03] as [Float])
    func backgroundNoise(level: Float) {
        #expect(tail(noise(0.5, level: level) + speech(2) + noise(0.3, level: level), noise(0.6, level: level)) == nil)
    }

    @Test("Rumble in the room neither hides the silence nor a faint final t")
    func rumble() {
        func tailWithRumble(_ before: [Float], _ after: [Float]) -> Double? {
            let audio = (before + after).enumerated().map { $1 + 0.003 * sin(Float($0) * 0.01) }
            return tail(Array(audio[..<before.count]), Array(audio[before.count...]))
        }
        #expect(tailWithRumble(room(0.5) + speech(2) + room(0.3), room(0.6)) == 0)
        let faintEnding = room(0.08) + speech(0.03, level: 0.004)
        #expect(tailWithRumble(room(0.5) + speech(2), faintEnding + room(0.6)).map { $0 >= 0.26 } == true)
    }

    @Test("Keeps the whole tail for a very quiet voice", arguments: [0, 0.0005] as [Float])
    func quietVoice(background: Float) {
        let quiet = speech(2, level: 0.002) + noise(0.3, level: background)
        #expect(tail(noise(0.5, level: background) + quiet, noise(0.6, level: background)) == nil)
    }

    @Test("Silence is relative to how loud the recording is", arguments: [0.25, 1, 4] as [Float])
    func relativeToLoudness(gain: Float) {
        let before = (room(0.5) + speech(2) + room(0.3)).map { $0 * gain }
        #expect(tail(before, room(0.6).map { $0 * gain }) == 0)
    }

    @Test("Keeps the whole tail without enough audio to judge", arguments: [0, 0.3, 0.8])
    func tooLittleAudio(seconds: Double) {
        #expect(tail(speech(seconds / 2) + room(seconds / 2), []) == nil)
    }

    @Test("Keeps the whole tail when nobody spoke")
    func noSpeech() {
        #expect(tail(room(2), room(0.6)) == nil)
        #expect(tail(noise(2, level: 0), noise(0.6, level: 0)) == nil)
    }

    @Test("Waits for a late buffer that holds the moment of the release")
    func lateBuffer() {
        var tail = RecordingTail()
        tail.append(speech(2) + room(0.3), capturedUntil: 2.3)
        tail.release(at: 2.35)
        #expect(!tail.canStop)
        tail.append(speech(0.1), capturedUntil: 2.4)
        #expect(!tail.canStop)
        tail.append(room(0.1), capturedUntil: 2.5)
        #expect(!tail.canStop)
        tail.append(room(0.1), capturedUntil: 2.6)
        #expect(tail.canStop)
    }

    @Test("Never ends early before the release or without capture times")
    func unknownTimes() {
        var tail = RecordingTail()
        tail.append(speech(2) + room(0.5), capturedUntil: 2.5)
        #expect(!tail.canStop)

        var untimed = RecordingTail()
        untimed.append(speech(2) + room(0.5), capturedUntil: nil)
        untimed.release(at: 2)
        #expect(!untimed.canStop)
    }

    // MARK: - Synthetic audio

    /// Seconds of audio after the release until the recording may end, fed in steps of 10 ms. Nil means the whole tail.
    private func tail(_ before: [Float], _ after: [Float]) -> Double? {
        var tail = RecordingTail()
        let released = Double(before.count) / 16_000
        tail.append(before, capturedUntil: released)
        tail.release(at: released)
        var step = 0
        while !tail.canStop {
            step += 1
            guard step * 160 <= after.count, step < 40 else { return nil }
            tail.append(Array(after[(step - 1) * 160 ..< step * 160]), capturedUntil: released + Double(step) / 100)
        }
        return Double(step) / 100
    }

    private func speech(_ seconds: Double, level: Float = 0.1) -> [Float] {
        (0..<Int((seconds * 16_000).rounded())).map { level * sin(Float($0) * 0.2) }
    }

    private func room(_ seconds: Double) -> [Float] { noise(seconds, level: 0.0005) }

    private func noise(_ seconds: Double, level: Float) -> [Float] {
        var state: UInt32 = 1
        return (0..<Int((seconds * 16_000).rounded())).map { _ in
            state = state &* 1_664_525 &+ 1_013_904_223
            return level * (Float(state) / Float(UInt32.max) * 2 - 1)
        }
    }
}

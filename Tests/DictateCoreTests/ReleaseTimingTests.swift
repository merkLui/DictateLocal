import DictateCore
import Testing

@Suite("Release timing")
struct ReleaseTimingTests {
    @Test("Reports the seconds since the release for every step")
    func allSteps() {
        var timing = ReleaseTiming(releasedAt: 100)
        timing.recordingEndedAt = 100.125
        timing.textReadyAt = 100.5
        timing.textReadAt = 100.75
        #expect(timing.logFields == ["recordingEndedAfter": "0.125", "textReadyAfter": "0.500", "textReadAfter": "0.750"])
    }

    @Test("Leaves out a step that was never reached")
    func missingStep() {
        var timing = ReleaseTiming(releasedAt: 100)
        timing.textReadyAt = 101
        #expect(timing.logFields == ["textReadyAfter": "1.000"])
    }
}

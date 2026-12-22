import Testing
@testable import DictateCore

@Suite("CohereNanoTranscriber")
struct CohereNanoTranscriberTests {
    @Test("A window counts once its 35 seconds of 16 kHz audio are complete", arguments: [
        (0, 0), (559_999, 0), (560_000, 1), (1_039_999, 1), (1_040_000, 2), (2_160_000, 4),
    ])
    func fullWindows(samples: Int, expected: Int) {
        #expect(CohereNanoTranscriber.fullWindows(in: samples) == expected)
    }
}

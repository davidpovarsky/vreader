import Testing
@testable import vreader

@Suite("Readr Listen rate")
@MainActor
struct ReadrListenRateTests {
    @Test(arguments: [(Float(0), "0.5x"), (0.25, "0.75x"), (0.5, "1x"), (0.75, "1.5x"), (1, "2x")])
    func normalSpeedIsTheActualDefaultRate(rate: Float, label: String) {
        #expect(TTSControlBar.speedLabel(for: rate) == label)
    }

    @Test(arguments: [false, true])
    func changingRateUsesRetainedCursorAndPreservesPause(paused: Bool) {
        let mock = MockSpeechSynthesizer()
        let service = TTSService(synthesizerFactory: { mock }, audioSession: .immediateForTesting())
        service.startSpeaking(text: "First. Second.")
        service.simulateWillSpeakRange(location: 7, length: 6, fromOffset: 0)
        if paused { service.pause() }
        service.rate = 0.75
        #expect(mock.lastUtteranceText == "Second.")
        #expect(mock.lastUtteranceRate == 0.75)
        #expect(service.currentOffsetUTF16 == 7)
        #expect(service.state == (paused ? .paused : .speaking))
    }
}

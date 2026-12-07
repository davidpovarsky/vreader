#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration literal source normalization")
@MainActor
struct ReadrNarrationNormalizationTests {
    @Test(arguments: [false, true])
    func aNewPlaybackRetainsTheActualUTF16Source(decomposedFirst: Bool) throws {
        let pair = texts(decomposedFirst: decomposedFirst)
        // Swift equality deliberately considers these strings equivalent.
        #expect(pair.old == pair.new)
        #expect(pair.old.utf16.count != pair.new.utf16.count)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        service.startSpeaking(text: pair.old, context: .init(documentOffsetUTF16: 500))
        service.startSpeaking(text: pair.new, context: .init(documentOffsetUTF16: 500))
        let cursor = try #require(service.narration.cursor)
        #expect(cursor.text.utf16.elementsEqual(pair.new.utf16))
        #expect(cursor.lengthUTF16 == pair.new.utf16.count)
        #expect(cursor.adjacentSentenceOffset(from: 0, forward: true)
            == (pair.new as NSString).range(of: "Next").location)
    }

    @Test(arguments: [false, true])
    func equivalentReplacementRebuildsGlobalSentenceRanges(decomposedFirst: Bool) throws {
        let pair = texts(decomposedFirst: decomposedFirst)
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        let ui = TextReaderUIState()
        let coordinator = TTSHighlightCoordinator(ttsService: service, uiState: ui)
        service.startSpeaking(text: pair.new, context: .init(documentOffsetUTF16: 500))
        coordinator.ensureConfigured(text: pair.old, sourceOffset: 500)
        coordinator.ensureConfigured(text: pair.new, sourceOffset: 500)
        let second = 500 + (pair.new as NSString).range(of: "Next").location
        coordinator.updateHighlight(offset: second + 2)
        #expect(ui.highlightRange?.location == second)
        #expect(ui.scrollToOffset == second)
    }

    private func texts(decomposedFirst: Bool) -> (old: String, new: String) {
        let composed = "Caf\u{00E9}. Next sentence."
        let decomposed = "Cafe\u{0301}. Next sentence."
        return decomposedFirst ? (decomposed, composed) : (composed, decomposed)
    }
}
#endif

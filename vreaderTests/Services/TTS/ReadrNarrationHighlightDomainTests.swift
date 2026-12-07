#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Readr narration chapter highlight coordinates")
@MainActor
struct ReadrNarrationHighlightDomainTests {
    @Test func chapterLocalTextUsesGlobalSpeakingOffsetAndProducesGlobalUIRange() throws {
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        let ui = TextReaderUIState()
        let coordinator = TTSHighlightCoordinator(ttsService: service, uiState: ui)
        let text = "First 🌍. Second שָׁלוֹם."
        let local = (text as NSString).range(of: "Second").location
        service.startSpeaking(text: text, fromOffset: local, context: .init(documentOffsetUTF16: 500))
        coordinator.configure(text: text, sourceOffset: 500)
        coordinator.updateHighlight(offset: try #require(service.documentCursorUTF16))
        #expect(ui.highlightRange?.location == 500 + local)
        #expect(ui.scrollToOffset == 500 + local)
        #expect(coordinator.sentenceRange(containing: 10) == nil)
    }

    @Test func replacingAChapterReconfiguresTokenizationAndClearsStaleHighlight() {
        let service = TTSService(synthesizerFactory: { MockSpeechSynthesizer() }, audioSession: .immediateForTesting())
        defer { service.stop() }
        let ui = TextReaderUIState()
        let coordinator = TTSHighlightCoordinator(ttsService: service, uiState: ui)
        service.startSpeaking(text: "New chapter.", context: .init(documentOffsetUTF16: 900))
        coordinator.ensureConfigured(text: "Old chapter.", sourceOffset: 100)
        coordinator.ensureConfigured(text: "New chapter.", sourceOffset: 900)
        coordinator.updateHighlight(offset: 900)
        #expect(ui.highlightRange?.location == 900)
        coordinator.updateHighlight(offset: 100)
        #expect(ui.highlightRange == nil)
    }
}
#endif

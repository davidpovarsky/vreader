#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr layout handoff uses the current source anchor")
@MainActor
struct ReadrTextLayoutHandoffTests {
    @Test func switchingSurfacesNeverReusesTheBooksInitialOffset() throws {
        let text = String(repeating: "A paragraph that wraps into native pages.\n", count: 80)
        let attributed = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 18)])
        var handoff = ReadrTextLayoutHandoff()
        handoff.initialize(layout: .scroll)
        let uiState = TextReaderUIState()
        let initialOffset = 5
        let currentSourceOffset = 750
        handoff.commit(layout: .paged, sourceOffset: currentSourceOffset)
        uiState.updatePagination(isPagedMode: true, attributedText: attributed,
            initialRestoreOffset: handoff.restoreOffset ?? initialOffset,
            autoPageTurnEnabled: false, autoPageTurnInterval: 5,
            viewportSize: CGSize(width: 270, height: 300))
        let navigator = try #require(uiState.pageNavigator)
        navigator.configureSpread(columns: 2)
        #expect(navigator.currentAnchorUTF16 == currentSourceOffset)
        navigator.nextPage()
        let laterSourceOffset = try #require(uiState.syncPagedState())
        handoff.commit(layout: .scroll, sourceOffset: laterSourceOffset)
        uiState.updatePagination(isPagedMode: false, attributedText: attributed,
            initialRestoreOffset: handoff.restoreOffset ?? initialOffset,
            autoPageTurnEnabled: false, autoPageTurnInterval: 5)
        #expect(uiState.pageNavigator == nil)
        #expect(handoff.restoreOffset == laterSourceOffset)
        #expect(handoff.restoreOffset != initialOffset)
        #expect(handoff.activeLayout == .scroll)
        #expect(handoff.revision == 2)
    }
}
#endif

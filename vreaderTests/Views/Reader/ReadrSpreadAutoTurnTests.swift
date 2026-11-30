#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr auto turn stops at the final native spread")
@MainActor
struct ReadrSpreadAutoTurnTests {
    @Test(arguments: [true, false])
    func lastEvenOrOddSpreadStopsWithoutFalsePositionWrites(even: Bool) async throws {
        let navigator = try makeNavigator(even: even)
        navigator.configureSpread(columns: 2)
        let lastSpreadStart = ((navigator.totalPages - 1) / 2) * 2
        navigator.jumpToPage(lastSpreadStart)
        let initialAnchor = navigator.currentAnchorUTF16
        let turner = AutoPageTurner()
        turner.interval = 1
        var advances = 0
        turner.onAdvance = { advances += 1 }
        turner.start(navigator: navigator)
        defer { turner.stop() }

        // Wait for the actual timer outcome. A fixed delay can expire before
        // the new MainActor timer task even begins under a loaded suite.
        await pollUntil { turner.state == .idle }

        #expect(turner.state == .idle)
        #expect(advances == 0)
        #expect(navigator.currentPage == lastSpreadStart)
        #expect(navigator.currentAnchorUTF16 == initialAnchor)
    }

    @Test func oneRealSpreadAdvanceProducesOneCallbackThenStops() async throws {
        let navigator = try makeNavigator(even: true)
        navigator.configureSpread(columns: 2)
        let lastSpreadStart = ((navigator.totalPages - 1) / 2) * 2
        navigator.jumpToPage(lastSpreadStart - 2)
        let turner = AutoPageTurner()
        turner.interval = 1
        var advances = 0
        turner.onAdvance = { advances += 1 }
        turner.start(navigator: navigator)
        defer { turner.stop() }

        await pollUntil { turner.state == .idle }

        #expect(turner.state == .idle)
        #expect(advances == 1)
        #expect(navigator.currentPage == lastSpreadStart)
    }

    private func makeNavigator(even: Bool) throws -> NativeTextPageNavigator {
        let navigator = NativeTextPageNavigator()
        let paragraph = "A real native paragraph with an exact source offset and enough words to wrap.\n"
        // Build actual TextKit pages of both parities. No synthetic totalPages
        // override: platform font metrics decide the page boundaries.
        for count in 1...60 {
            navigator.paginate(text: String(repeating: paragraph, count: count),
                font: .systemFont(ofSize: 18), viewportSize: CGSize(width: 280, height: 180))
            if navigator.totalPages >= 4, navigator.totalPages.isMultiple(of: 2) == even {
                return navigator
            }
        }
        throw FixtureError.missingParity
    }

    private enum FixtureError: Error { case missingParity }
}
#endif

#if canImport(UIKit)
import PDFKit
import SwiftUI
import Testing
import UIKit
@testable import vreader

@Suite("Reader viewport is independent of the bars")
struct ReaderViewportGeometryTests {
    private func sample(top: CGFloat, bottom: CGFloat, width: CGFloat = 402,
                        shown: Bool, keyboard: Bool = false) -> ReaderViewportMemory.Sample {
        ReaderViewportMemory.Sample(top: top, bottom: bottom, width: width,
                                    chromeVisible: shown, bottomIsOccupied: keyboard)
    }

    @Test func clearanceSurvivesHidingAndShowingTheBars() {
        var memory = ReaderViewportMemory()
        let shown = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        #expect(shown == ReaderViewportClearance(top: 116, bottom: 86))
        let hidden = memory.clearance(for: sample(top: 62, bottom: 34, shown: false))
        #expect(hidden == shown)
        // The first pass after showing them still has the old safe area.
        let revealing = memory.clearance(for: sample(top: 62, bottom: 34, shown: true))
        #expect(revealing == shown)
        let again = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        #expect(again == shown)
    }

    /// A transparent bar needs a document that scrolls beneath it.
    @Test func barsFloatOnlyOverScrollingDocuments() {
        func bars(_ format: BookFormat, _ layout: EPUBLayoutPreference, paged: Bool = true,
                  reading: Bool = false, shown: Bool = true) -> ReaderFloatingBars {
            .resolve(format: format, layout: layout, textCanBePaged: paged,
                     pdfReadingView: reading, chromeVisible: shown)
        }
        for format in [BookFormat.txt, .md, .epub] {
            #expect(bars(format, .scroll) == .shown)
            #expect(bars(format, .scroll, shown: false) == .hidden)
            #expect(bars(format, .paged) == .none)
        }
        #expect(bars(.txt, .paged, paged: false) == .shown)
        #expect(bars(.pdf, .paged) == .shown)
        #expect(bars(.pdf, .scroll, reading: true) == .none)
        #expect(bars(.azw3, .scroll) == .none)
    }

    @Test func keyboardIsNotABar() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        let typing = memory.clearance(for: sample(top: 116, bottom: 336, shown: true, keyboard: true))
        #expect(typing.bottom == CGFloat(86))
    }

    @Test func rotationReplacesTheClearanceAndKeepsRoomForHiddenBars() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        _ = memory.clearance(for: sample(top: 62, bottom: 34, shown: false))
        let hidden = memory.clearance(for: sample(top: 0, bottom: 21, width: 750, shown: false))
        #expect(hidden == ReaderViewportClearance(top: 54, bottom: 73))

        var visible = ReaderViewportMemory()
        _ = visible.clearance(for: sample(top: 116, bottom: 86, shown: true))
        let rotated = visible.clearance(for: sample(top: 54, bottom: 70, width: 750, shown: true))
        #expect(rotated == ReaderViewportClearance(top: 54, bottom: 70))
    }

    @Test(arguments: [ReaderViewportGeometry.Extent.window, .belowTopBar, .betweenBars])
    func spanIsTheSameWithAndWithoutBars(extent: ReaderViewportGeometry.Extent) {
        let clearance = ReaderViewportClearance(top: 116, bottom: 86)
        let shown = ReaderViewportGeometry.span(extent,
            region: CGRect(x: 0, y: 116, width: 402, height: 672), bottomInset: 86, clearance: clearance)
        let hidden = ReaderViewportGeometry.span(extent,
            region: CGRect(x: 0, y: 62, width: 402, height: 778), bottomInset: 34, clearance: clearance)
        #expect(shown.minY == hidden.minY)
        #expect(shown.height == hidden.height)
    }

    private let clearance = ReaderViewportClearance(top: 116, bottom: 138)

    @Test func snappedLineLandsJustBelowTheBars() {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 2000, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0, contentHeight: 9000)
        #expect(CGFloat(2000 + 132) - y == CGFloat(116))
    }

    @Test func searchMatchKeepsHeadroomInsideTheFreeArea() {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 2000, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0.25, contentHeight: 9000)
        #expect(CGFloat(2000 + 132) - y == CGFloat(116 + 155)) // a quarter of the free 620pt
    }

    @Test func firstLineStaysAtTheStart() {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 0, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0.25, contentHeight: 9000)
        #expect(y == CGFloat(0))
    }

    @Test func lastLineIsClampedAndClearsTheBottomBars() {
        // 8700 + a 20pt line + 132 top inset + 154 bottom inset.
        let y = ReaderViewportGeometry.scrollOffset(lineY: 8700, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0, contentHeight: 9006)
        #expect(y == CGFloat(9006 - 874))
        #expect(CGFloat(8700 + 20 + 132) - y <= CGFloat(874 - 138))
    }

    @Test(arguments: [CGFloat(0), CGFloat(0.25)])
    func zeroClearanceKeepsTheOriginalFormula(fraction: CGFloat) {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 2000, topInset: 16, viewportHeight: 800,
            clearance: .zero, headroomFraction: fraction, contentHeight: nil)
        #expect(y == TXTOffsetMapper.scrollOffsetForVisibleMatch(lineY: 2000, viewportHeight: 800,
            topInset: 16, headroomFraction: fraction))
    }

    @Test(arguments: [(CGFloat(0), CGFloat(-116)), (CGFloat(2000), CGFloat(1884)), (CGFloat(4990), CGFloat(4264))])
    func insetScrollViewClampsAtBothEnds(target: CGFloat, expected: CGFloat) {
        let y = ReaderViewportGeometry.insetScrollOffset(targetY: target, viewportHeight: 874,
            insetTop: 116, insetBottom: 138, contentHeight: 5000)
        #expect(y == expected)
    }

    @Test func aFilledPDFGetsExactlyTheBarsRoom() {
        // PDFKit's own value never adds to ours, whether it is larger or gone.
        for current in [CGFloat(0), CGFloat(116), CGFloat(232)] {
            let inset = ReaderViewportGeometry.reservedInset(current: current, applied: CGFloat(116),
                wanted: CGFloat(116), fillsViewport: true)
            #expect(inset == CGFloat(116))
        }
    }

    @Test func aShortPDFKeepsPDFKitsCentring() {
        let centred = ReaderViewportGeometry.reservedInset(current: CGFloat(300), applied: CGFloat(116),
            wanted: CGFloat(116), fillsViewport: false)
        #expect(centred == CGFloat(300))
        let rotated = ReaderViewportGeometry.reservedInset(current: CGFloat(116), applied: CGFloat(116),
            wanted: CGFloat(54), fillsViewport: false)
        #expect(rotated == CGFloat(54))
    }

    /// iPad: during the push the bar is counted twice, 32 + 54 + 54.
    @Test func aStaleLargerFirstMeasureSettlesWithoutAToggle() {
        var memory = ReaderViewportMemory()
        let stale = memory.clearance(for: sample(top: 140, bottom: 20, width: 834, shown: true))
        #expect(stale.top == CGFloat(140))
        // From the document's own surface, which ignores the bottom.
        let settled = memory.clearance(for: sample(top: 86, bottom: 20, width: 834, shown: true, keyboard: true))
        #expect(settled == ReaderViewportClearance(top: 86, bottom: 20))
        // Hiding still keeps the larger, shown value, and so does the return.
        let steps: [(top: CGFloat, shown: Bool)] = [
            (CGFloat(86), false), (CGFloat(32), false), (CGFloat(32), true),
            (CGFloat(60), true), (CGFloat(86), true)
        ]
        for step in steps {
            let value = memory.clearance(for: sample(top: step.top, bottom: 20, width: 834, shown: step.shown))
            #expect(value == settled)
        }
    }

    @Test func aFirstMeasureWithoutTheBarGrowsToTheBar() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 32, bottom: 20, width: 834, shown: true))
        let settled = memory.clearance(for: sample(top: 86, bottom: 20, width: 834, shown: true))
        #expect(settled.top == CGFloat(86))
    }

    @Test func shownBarsThatShrinkReleaseTheirRoom() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 86, bottom: 74, width: 834, shown: true))
        let wide = memory.clearance(for: sample(top: 86, bottom: 20, width: 834, shown: true))
        #expect(wide.bottom == CGFloat(20))
    }

#if DEBUG
    @Test @MainActor func anOpenReaderOutranksOnlyALaunchOverride() {
        #expect(ReaderLaunchAppearance.resolve(launch: .dark, reader: .light) == .light)
        #expect(ReaderLaunchAppearance.resolve(launch: .dark, reader: nil) == .dark)
        #expect(ReaderLaunchAppearance.resolve(launch: nil, reader: .light) == nil)
    }
#endif

    private func correct(_ start: inout ReaderDocumentStart, _ offset: CGFloat, inset: CGFloat = CGFloat(116),
                         moving: Bool = false) -> CGFloat? {
        start.correction(offset: offset, insetTop: inset, firstPageTop: CGFloat(3), isInteracting: moving)
    }

    /// Offsets as captured: open, first layout, bars hidden, shown, strip.
    @Test func pdfStaysAtItsStartThroughOpenTogglesAndStrip() {
        var start = ReaderDocumentStart()
        let step1 = correct(&start, -229)
        #expect(step1 == CGFloat(-116)) // opened one bar too low
        let step2 = correct(&start, -116)
        #expect(step2 == nil)
        let step3 = correct(&start, 0)
        #expect(step3 == CGFloat(-116))    // hidden: inset was dropped
        let step4 = correct(&start, -116)
        #expect(step4 == nil)           // shown
        let step5 = correct(&start, -168, inset: CGFloat(86))
        #expect(step5 == CGFloat(-86)) // iPad strip
        let step6 = correct(&start, -116, inset: CGFloat(54))
        #expect(step6 == CGFloat(-54)) // rotation
        #expect(start.isAtStart)
    }

    @Test func pdfKeepsAPositionTheReaderChose() {
        var start = ReaderDocumentStart()
        let step7 = correct(&start, -60, moving: true)
        #expect(step7 == nil)
        let step8 = correct(&start, -60)
        #expect(step8 == nil)
        let step9 = correct(&start, 0)
        #expect(step9 == nil)
        let step10 = correct(&start, 1500)
        #expect(step10 == nil)
        #expect(!start.isAtStart)
        // Back to the top by hand: held there again.
        let step11 = correct(&start, -116, moving: true)
        #expect(step11 == nil)
        let step12 = correct(&start, 0)
        #expect(step12 == CGFloat(-116))
    }

    @Test func pdfNavigationIsNotUndone() {
        var start = ReaderDocumentStart()
        start.didNavigate()
        let step13 = correct(&start, 520)
        #expect(step13 == nil)
        #expect(!start.isAtStart)
        start.didNavigate()
        let step14 = correct(&start, 3)
        #expect(step14 == CGFloat(-116)) // first page: its start
    }

    @Test @MainActor func pdfPageStaysPutWhenTheHostSafeAreaChanges() async throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        let view = ReadrPDFViewportView(frame: window.bounds)
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = try ReadrPDFSelectionFixture.document(texts: ["One", "Two", "Three"])
        view.viewportClearance = ReaderViewportClearance(top: 116, bottom: 86)
        host.view.addSubview(view)
        window.layoutIfNeeded()
        await Task.yield()
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let scroll = try #require(view.nativePresentationPanGestureRecognizer?.view as? UIScrollView)
        #expect(scroll.contentInsetAdjustmentBehavior == .never)
        #expect(scroll.adjustedContentInset.top == CGFloat(116))
        #expect(scroll.contentOffset.y == CGFloat(-116))
        let inset = scroll.adjustedContentInset
        let offset = scroll.contentOffset
        let scale = view.scaleFactor
        // What a bar toggle does to the hosting controller's safe area.
        host.additionalSafeAreaInsets.top = 54
        window.layoutIfNeeded()
        view.setNeedsLayout()
        view.layoutIfNeeded()
        #expect(scroll.adjustedContentInset == inset)
        #expect(scroll.contentOffset == offset)
        #expect(view.scaleFactor == scale)
        // What PDFKit was seen to do on its own, without a layout pass here.
        scroll.contentInset = .zero
        #expect(scroll.contentInset.top == CGFloat(116))
        scroll.contentOffset.y = CGFloat(0)
        #expect(scroll.contentOffset == offset)
        scroll.contentOffset.y = CGFloat(-229)
        #expect(scroll.contentOffset == offset)
        let first = try #require(view.document?.page(at: 0))
        view.go(to: first)
        #expect(scroll.contentOffset == offset)
    }

    @Test @MainActor func windowAppearanceIsRestoredByItsLastReader() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.overrideUserInterfaceStyle = .dark
        let ledger = ReaderWindowAppearance.Ledger()
        let first = NSObject()
        let second = NSObject()
        ledger.apply(.light, to: window, owner: first)
        #expect(window.overrideUserInterfaceStyle == .light)
        ledger.apply(.light, to: window, owner: second)
        ledger.restore(window, owner: first)
        #expect(window.overrideUserInterfaceStyle == .light)
        ledger.restore(window, owner: second)
        #expect(window.overrideUserInterfaceStyle == .dark)
    }
}
#endif

#if canImport(UIKit)
import PDFKit
import SwiftUI
import Testing
import UIKit
@testable import vreader

@Suite("Reader viewport is independent of the bars")
struct ReaderViewportGeometryTests {
    private func sample(top: CGFloat, bottom: CGFloat, width: CGFloat = 402, height: CGFloat = 874,
                        shown: Bool, keyboard: Bool = false) -> ReaderViewportMemory.Sample {
        ReaderViewportMemory.Sample(top: top, bottom: bottom, width: width, windowHeight: height,
                                    chromeVisible: shown, keyboardVisible: keyboard)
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

    @Test func keyboardIsNotABar() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        let typing = memory.clearance(for: sample(top: 116, bottom: 336, shown: true, keyboard: true))
        #expect(typing.bottom == 86)
    }

    @Test func rotationReplacesTheClearanceAndKeepsRoomForHiddenBars() {
        var memory = ReaderViewportMemory()
        _ = memory.clearance(for: sample(top: 116, bottom: 86, shown: true))
        _ = memory.clearance(for: sample(top: 62, bottom: 34, shown: false))
        let hidden = memory.clearance(for: sample(top: 0, bottom: 21, width: 750, height: 402, shown: false))
        #expect(hidden == ReaderViewportClearance(top: 54, bottom: 73))

        var visible = ReaderViewportMemory()
        _ = visible.clearance(for: sample(top: 116, bottom: 86, shown: true))
        let rotated = visible.clearance(for: sample(top: 54, bottom: 70, width: 750, height: 402, shown: true))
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
        #expect(2000 + 132 - y == 116)
    }

    @Test func searchMatchKeepsHeadroomInsideTheFreeArea() {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 2000, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0.25, contentHeight: 9000)
        #expect(2000 + 132 - y == 116 + 155) // a quarter of the free 620pt
    }

    @Test func firstLineStaysAtTheStart() {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 0, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0.25, contentHeight: 9000)
        #expect(y == 0)
    }

    @Test func lastLineIsClampedAndClearsTheBottomBars() {
        // 8700 + a 20pt line + 132 top inset + 154 bottom inset.
        let y = ReaderViewportGeometry.scrollOffset(lineY: 8700, topInset: 132, viewportHeight: 874,
            clearance: clearance, headroomFraction: 0, contentHeight: 9006)
        #expect(y == 9006 - 874)
        #expect(8700 + 20 + 132 - y <= 874 - 138)
    }

    @Test(arguments: [CGFloat(0), 0.25])
    func zeroClearanceKeepsTheOriginalFormula(fraction: CGFloat) {
        let y = ReaderViewportGeometry.scrollOffset(lineY: 2000, topInset: 16, viewportHeight: 800,
            clearance: .zero, headroomFraction: fraction, contentHeight: nil)
        #expect(y == TXTOffsetMapper.scrollOffsetForVisibleMatch(lineY: 2000, viewportHeight: 800,
            topInset: 16, headroomFraction: fraction))
    }

    @Test(arguments: [(CGFloat(0), CGFloat(-116)), (2000, 1884), (4990, 4264)])
    func insetScrollViewClampsAtBothEnds(target: CGFloat, expected: CGFloat) {
        let y = ReaderViewportGeometry.insetScrollOffset(targetY: target, viewportHeight: 874,
            insetTop: 116, insetBottom: 138, contentHeight: 5000)
        #expect(y == expected)
    }

    @Test func pdfInsetReplacesOnlyItsOwnEarlierValue() {
        #expect(ReaderViewportGeometry.reservedInset(current: 0, applied: nil, wanted: 116) == 116)
        #expect(ReaderViewportGeometry.reservedInset(current: 116, applied: 116, wanted: 54) == 54)
        #expect(ReaderViewportGeometry.reservedInset(current: 300, applied: 116, wanted: 116) == 300)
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
        #expect(scroll.adjustedContentInset.top >= 116)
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
    }
}
#endif

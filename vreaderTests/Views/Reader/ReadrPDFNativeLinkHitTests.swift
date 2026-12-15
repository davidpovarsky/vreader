#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
import UIKit
@testable import vreader

@Suite("Readr native PDF links keep ownership of their touches") @MainActor
struct ReadrPDFNativeLinkHitTests {
    @Test(arguments: [CGFloat(0.75), 1, 1.5])
    func internalLinkRejectsTheReaderTapBeforeNativeNavigationAtEachZoom(zoom: CGFloat) async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views, zoom: zoom)
            defer { fixture.coordinator.pdfView = nil }
            let tap = UITapGestureRecognizer()
            #expect(abs(fixture.view.scaleFactor - zoom) < 0.001)
            #expect(ReadrPDFNativeLinkHitTest.containsLink(at: fixture.point, in: fixture.view))
            let accepts = fixture.coordinator.shouldReceive(tap, at: fixture.point)
            #expect(!accepts)
            #expect(fixture.view.currentPage === fixture.first)
            #expect(fixture.annotation.destination?.page === fixture.second)
            // PDFKit remains the only navigator. The pre-touch decision was made
            // against the original page, before this actual native destination move.
            fixture.view.go(to: try #require(fixture.annotation.destination))
            #expect(fixture.view.currentPage === fixture.second)
        }
    }

    @Test func nativeURLLinkIsNotReplacedWithAReaderPageTurn() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.coordinator.pdfView = nil }
            let url = try #require(URL(string: "https://example.invalid/readr-synthetic-link"))
            fixture.annotation.destination = nil
            fixture.annotation.action = PDFActionURL(url: url)
            #expect(ReadrPDFNativeLinkHitTest.containsLink(at: fixture.point, in: fixture.view))
            #expect(!fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: fixture.point))
            #expect((fixture.annotation.action as? PDFActionURL)?.url == url)
            #expect(fixture.view.currentPage === fixture.first)
        }
    }

    @Test func hiddenAndInertLinksDoNotSuppressOrdinaryReaderTouches() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.coordinator.pdfView = nil }
            fixture.annotation.shouldDisplay = false
            #expect(!ReadrPDFNativeLinkHitTest.containsLink(at: fixture.point, in: fixture.view))
            #expect(fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: fixture.point))
            fixture.annotation.shouldDisplay = true
            fixture.annotation.destination = nil
            fixture.annotation.action = nil
            fixture.annotation.url = nil
            #expect(!ReadrPDFNativeLinkHitTest.containsLink(at: fixture.point, in: fixture.view))
            #expect(fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: fixture.point))
        }
    }

    @Test func ordinaryContentHighlightAnnotationsAndOffPageMissesKeepTheirTapRoute() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.coordinator.pdfView = nil }
            let bounds = CGRect(x: 340, y: 650, width: 120, height: 30)
            fixture.first.addAnnotation(PDFAnnotation(bounds: bounds, forType: .highlight, withProperties: nil))
            let point = fixture.view.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: fixture.first)
            try #require(fixture.view.bounds.contains(point))
            #expect(!ReadrPDFNativeLinkHitTest.containsLink(at: point, in: fixture.view))
            #expect(fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: point))
            for miss in [CGPoint(x: -10, y: 20), CGPoint(x: CGFloat.nan, y: 20)] {
                #expect(!ReadrPDFNativeLinkHitTest.containsLink(at: miss, in: fixture.view))
                #expect(fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: miss))
            }
        }
    }

    @Test func longPressPinchPanAndExistingSelectionRemainUntouched() async throws {
        try await withPDFKitTestViews { views in
            let fixture = try makeFixture(views: views)
            defer { fixture.coordinator.pdfView = nil }
            let selection = try ReadrPDFSelectionFixture.selection(in: fixture.document, pages: [0])
            fixture.view.setCurrentSelection(selection, animate: false)
            let selectedText = fixture.view.currentSelection?.string
            let recognizers: [UIGestureRecognizer] = [
                UILongPressGestureRecognizer(), UIPinchGestureRecognizer(), UIPanGestureRecognizer()
            ]
            for recognizer in recognizers {
                #expect(fixture.coordinator.shouldReceive(recognizer, at: fixture.point))
            }
            #expect(fixture.view.currentSelection?.string == selectedText)
            #expect(fixture.coordinator.gestureRecognizer(UITapGestureRecognizer(),
                shouldRecognizeSimultaneouslyWith: UIPinchGestureRecognizer()))
            fixture.coordinator.pdfView = nil
            #expect(fixture.coordinator.shouldReceive(UITapGestureRecognizer(), at: fixture.point))
        }
    }

    private func makeFixture(views: PDFKitTestViewScope, zoom: CGFloat = 1) throws -> (document: PDFDocument, view: PDFView,
        first: PDFPage, second: PDFPage, annotation: PDFAnnotation, point: CGPoint,
        coordinator: PDFViewBridge.Coordinator) {
        let document = try ReadrPDFSelectionFixture.document(texts: ["Native link source page", "Native destination page"])
        let view = views.makeView(document: document)
        view.autoScales = false
        view.scaleFactor = zoom
        let first = try #require(document.page(at: 0))
        let second = try #require(document.page(at: 1))
        let annotation = PDFAnnotation(bounds: CGRect(x: 48, y: 650, width: 160, height: 30),
                                       forType: .link, withProperties: nil)
        annotation.destination = PDFDestination(page: second, at: CGPoint(x: 0, y: 600))
        first.addAnnotation(annotation)
        let top = PDFDestination(page: first, at: CGPoint(x: 0, y: 792))
        top.zoom = zoom
        view.go(to: top)
        view.layoutIfNeeded()
        let point = view.convert(CGPoint(x: annotation.bounds.midX, y: annotation.bounds.midY), from: first)
        try #require(view.bounds.contains(point))
        let coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        coordinator.pdfView = view
        coordinator.pagedLayout = .paged
        return (document, view, first, second, annotation, point, coordinator)
    }
}
#endif

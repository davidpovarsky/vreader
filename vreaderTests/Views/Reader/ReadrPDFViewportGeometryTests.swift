#if canImport(UIKit)
import Foundation
import PDFKit
import Testing
import UIKit
@testable import vreader

/// Native PDFKit geometry on a mounted UIKit view. The real app's pinch,
/// thumbnail toggle and rotation remain a separate required UI acceptance.
@Suite("Readr PDF manual viewport survives presentation geometry", .serialized) @MainActor
struct ReadrPDFViewportGeometryTests {
    @Test func sizeRoundTripsRetainTheActualLinkPointZoomAndSelection() throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let selection = try #require(fixture.page.selection(for: NSRange(location: 0, length: 5)))
        fixture.view.setCurrentSelection(selection, animate: false)
        let selected = fixture.view.currentSelection?.string
        let anchor = fixture.linkFrame
        let scale = fixture.view.scaleFactor
        let identity = fixture.connection.documentIdentity
        for size in [CGSize(width: 860, height: 734), CGSize(width: 860, height: 598),
                     CGSize(width: 500, height: 904), CGSize(width: 860, height: 598)] {
            fixture.view.frame = CGRect(origin: .zero, size: size)
            fixture.view.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, anchor)
            #expect(fixture.view.document === fixture.document)
            #expect(fixture.view.currentPage === fixture.page)
            #expect(fixture.connection.documentIdentity == identity)
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
            #expect(!fixture.view.autoScales)
            #expect(fixture.view.currentSelection?.string == selected)
        }
    }

    @Test func nativeStripRecreationRetainsTheActualWithinPagePoint() throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let anchor = fixture.linkFrame
        for _ in 0..<3 {
            let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: fixture.view)
            #expect(strip.pdfView === fixture.view)
            #expect(strip.thumbnailSize == CGSize(width: 96, height: 128))
            expectSameRect(fixture.linkFrame, anchor)
            ReadrPDFThumbnailStrip.disconnect(strip)
            #expect(strip.pdfView == nil)
            expectSameRect(fixture.linkFrame, anchor)
        }
    }

    @Test func laterSamePageNavigationIsNeverReplayedOverByAnOldResize() async throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        fixture.view.frame.size.height = 734
        let before = fixture.linkFrame
        let pageBounds = fixture.page.bounds(for: .mediaBox)
        let target = PDFDestination(page: fixture.page,
            at: CGPoint(x: pageBounds.minX + 64, y: pageBounds.maxY - 140))
        target.zoom = fixture.view.scaleFactor
        fixture.view.go(to: target)
        fixture.view.layoutIfNeeded()
        let navigated = fixture.linkFrame
        #expect(abs(navigated.minY - before.minY) > 20)
        await Task.yield()
        fixture.view.layoutIfNeeded()
        expectSameRect(fixture.linkFrame, navigated)
    }

    @Test func documentReplacementAndDismantlingCancelTheCapturedViewport() throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["Replacement source"])
        fixture.view.preservingManualViewport {
            fixture.view.document = replacement
            fixture.connection.connect(fixture.view)
            fixture.view.autoScales = false
            fixture.view.scaleFactor = 0.8
        }
        #expect(fixture.view.document === replacement)
        #expect(abs(fixture.view.scaleFactor - 0.8) < 0.001)

        fixture.view.preservingManualViewport {
            fixture.view.invalidateViewportPreservation()
            fixture.view.scaleFactor = 1.1
        }
        #expect(abs(fixture.view.scaleFactor - 1.1) < 0.001)
        #expect(fixture.view.viewportConnection == nil)
    }

    @Test func automaticFitRemainsOwnedByPDFKit() throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        fixture.view.autoScales = true
        fixture.view.frame.size = CGSize(width: 500, height: 734)
        fixture.view.layoutIfNeeded()
        #expect(fixture.view.autoScales)
        #expect(fixture.view.document === fixture.document)
    }


    /// The earlier strip case only assigns pdfView on an unmounted strip.
    /// This case adds actual UIWindow attachment and deferred native layout.
    /// Public PDFView navigation below is not a replacement for the UI tap gate.
    @Test func mountedNativeStripRoundTripKeepsPointAndPermitsLaterNavigation() async throws {
        let fixture = try makeFixture()
        var mountedStrip: PDFThumbnailView?
        defer {
            if let strip = mountedStrip {
                ReadrPDFThumbnailStrip.disconnect(strip)
                strip.removeFromSuperview()
            }
            fixture.close()
        }
        let host = try #require(fixture.window.rootViewController?.view)
        let initialStrip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: fixture.view)
        mountedStrip = initialStrip
        initialStrip.frame = CGRect(x: 0, y: 598, width: 860, height: 116)
        host.addSubview(initialStrip)
        fixture.window.layoutIfNeeded()
        await Task.yield()
        fixture.window.layoutIfNeeded()
        #expect(initialStrip.window === fixture.window)

        let anchor = fixture.linkFrame
        let scale = fixture.view.scaleFactor
        let identity = fixture.connection.documentIdentity
        ReadrPDFThumbnailStrip.disconnect(initialStrip)
        initialStrip.removeFromSuperview()
        mountedStrip = nil
        fixture.view.frame.size.height = 734
        fixture.window.layoutIfNeeded()
        await Task.yield()
        fixture.window.layoutIfNeeded()
        expectSameRect(fixture.linkFrame, anchor)

        // Match the real hidden-to-shown boundary: a fresh native strip is
        // attached, then the PDF surface gives back its 136pt presentation area.
        let restoredStrip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: fixture.view)
        mountedStrip = restoredStrip
        restoredStrip.frame = CGRect(x: 0, y: 598, width: 860, height: 116)
        host.addSubview(restoredStrip)
        fixture.view.frame.size.height = 598
        fixture.window.layoutIfNeeded()
        expectSameRect(fixture.linkFrame, anchor)
        for _ in 0..<3 {
            await Task.yield()
            fixture.window.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, anchor)
        }
        #expect(restoredStrip.window === fixture.window)
        #expect(restoredStrip.pdfView === fixture.view)
        #expect(fixture.view.document === fixture.document)
        #expect(fixture.view.currentPage === fixture.page)
        #expect(fixture.connection.documentIdentity == identity)
        #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
        #expect(!fixture.view.autoScales)

        let destination = try #require(fixture.document.page(at: 2))
        fixture.view.go(to: destination)
        fixture.window.layoutIfNeeded()
        await Task.yield()
        fixture.window.layoutIfNeeded()
        #expect(fixture.view.currentPage === destination)
        #expect(restoredStrip.selectedPages?.contains { $0 === destination } == true)
        #expect(fixture.view.document === fixture.document)
        #expect(fixture.connection.documentIdentity == identity)
    }

    /// Keep one original native strip mounted while both sibling widths change.
    /// Each order flushes its first sibling before changing the second; constant
    /// heights isolate width ordering from rotation/window-coordinate changes.
    @Test func mountedNativeStripWidthRoundTripsPreserveAnchorInBothSiblingOrders() async throws {
        let fixture = try makeFixture()
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: fixture.connection.pdfView)
        defer {
            ReadrPDFThumbnailStrip.disconnect(strip)
            strip.removeFromSuperview()
            fixture.close()
        }
        let host = try #require(fixture.window.rootViewController?.view)
        strip.frame = CGRect(x: 0, y: 598, width: 860, height: 116)
        host.addSubview(strip)
        fixture.window.layoutIfNeeded()
        await Task.yield()
        fixture.window.layoutIfNeeded()
        try #require(strip.window === fixture.window)
        try #require(strip.pdfView === fixture.view)
        try #require(fixture.view.currentPage === fixture.page)
        #expect(strip.thumbnailSize == CGSize(width: 96, height: 128))

        let anchor = fixture.linkFrame
        let linkBounds = fixture.link.bounds
        let pointInPage = CGPoint(x: linkBounds.midX, y: linkBounds.midY)
        let pointAnchor = fixture.view.convert(pointInPage, from: fixture.page)
        let scale = fixture.view.scaleFactor
        let identity = fixture.connection.documentIdentity
        for pdfFirst in [true, false] {
            for width in [CGFloat(500), CGFloat(860)] {
                if pdfFirst {
                    fixture.view.frame.size.width = width
                    fixture.view.layoutIfNeeded()
                    strip.frame.size.width = width
                    strip.layoutIfNeeded()
                } else {
                    strip.frame.size.width = width
                    strip.layoutIfNeeded()
                    fixture.view.frame.size.width = width
                    fixture.view.layoutIfNeeded()
                }
                // Assert immediately after both updates, then after the same
                // three deferred layout opportunities as the mounted test.
                for settledPass in 0..<4 {
                    if settledPass > 0 { await Task.yield() }
                    fixture.window.layoutIfNeeded()
                    expectSameRect(fixture.linkFrame, anchor)
                    let point = fixture.view.convert(pointInPage, from: fixture.page)
                    #expect(abs(point.x - pointAnchor.x) < 0.5)
                    #expect(abs(point.y - pointAnchor.y) < 0.5)
                    #expect(fixture.view.bounds.width == width)
                    #expect(strip.bounds.width == width)
                    #expect(fixture.view.bounds.height == 598)
                    #expect(strip.bounds.height == 116)
                    #expect(strip.window === fixture.window)
                    #expect(strip.pdfView === fixture.view)
                    #expect(fixture.connection.pdfView === fixture.view)
                    #expect(fixture.view.document === fixture.document)
                    #expect(fixture.view.currentPage === fixture.page)
                    #expect(fixture.connection.documentIdentity == identity)
                    #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
                    #expect(!fixture.view.autoScales)
                }
            }
        }

        // Deliberate navigation after all width changes must remain effective;
        // an old structural anchor must not replay over it on a later turn.
        let destination = try #require(fixture.document.page(at: 2))
        fixture.view.go(to: destination)
        fixture.window.layoutIfNeeded()
        for _ in 0..<3 {
            await Task.yield()
            fixture.window.layoutIfNeeded()
            #expect(fixture.view.currentPage === destination)
            #expect(strip.selectedPages?.contains { $0 === destination } == true)
            #expect(fixture.view.document === fixture.document)
            #expect(fixture.connection.documentIdentity == identity)
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
            #expect(!fixture.view.autoScales)
        }
    }

    private func expectSameRect(_ actual: CGRect, _ expected: CGRect,
                                sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(actual.minX - expected.minX) < 0.5, sourceLocation: sourceLocation)
        #expect(abs(actual.minY - expected.minY) < 0.5, sourceLocation: sourceLocation)
        #expect(abs(actual.width - expected.width) < 0.5, sourceLocation: sourceLocation)
        #expect(abs(actual.height - expected.height) < 0.5, sourceLocation: sourceLocation)
    }

    @MainActor private final class Fixture {
        let window: UIWindow
        let view: ReadrPDFViewportView
        let connection: ReadrPDFViewConnection
        let document: PDFDocument
        let page: PDFPage
        let link: PDFAnnotation
        var linkFrame: CGRect { view.convert(link.bounds, from: page) }

        init(window: UIWindow, view: ReadrPDFViewportView, connection: ReadrPDFViewConnection,
             document: PDFDocument, page: PDFPage, link: PDFAnnotation) {
            self.window = window
            self.view = view
            self.connection = connection
            self.document = document
            self.page = page
            self.link = link
        }

        func close() {
            view.invalidateViewportPreservation()
            connection.disconnect(view)
            view.document = nil
            view.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private func makeFixture() throws -> Fixture {
        let document = try ReadrPDFSelectionFixture.document(
            texts: ["Previous source", "Native viewport source text", "Destination source"])
        let page = try #require(document.page(at: 1))
        let destinationPage = try #require(document.page(at: 2))
        let link = PDFAnnotation(bounds: CGRect(x: 180, y: 400, width: 160, height: 30),
                                 forType: .link, withProperties: nil)
        link.destination = PDFDestination(page: destinationPage, at: CGPoint(x: 0, y: 600))
        page.addAnnotation(link)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1200, height: 1000))
        let controller = UIViewController()
        window.rootViewController = controller
        let view = ReadrPDFViewportView(frame: CGRect(x: 0, y: 0, width: 860, height: 598))
        controller.view.addSubview(view)
        window.isHidden = false
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        view.autoScales = false
        view.minScaleFactor = 0.25
        view.maxScaleFactor = 8
        view.scaleFactor = 2.183391495869619
        window.layoutIfNeeded()
        let pageBounds = page.bounds(for: .mediaBox)
        let target = PDFDestination(page: page,
            at: CGPoint(x: pageBounds.minX + 48, y: pageBounds.maxY - 64))
        target.zoom = view.scaleFactor
        view.go(to: target)
        view.layoutIfNeeded()
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        view.viewportConnection = connection
        let fixture = Fixture(window: window, view: view, connection: connection,
                              document: document, page: page, link: link)
        do {
            let point = try #require(ReadrPDFNativeViewport.capture(connection: connection)?.point)
            #expect(point.x.isFinite && point.y.isFinite)
            try #require(view.currentPage === page)
            try #require(view.bounds.intersects(fixture.linkFrame))
        } catch {
            fixture.close()
            throw error
        }
        return fixture
    }
}


/// The production class has its own weak connection and geometry hooks.
/// Keep the original bare-PDFView controls unchanged and report this suite
/// separately if PDFKit's deferred work outlives the same bounded wait.
@Suite("Readr PDF production viewport ownership", .serialized) @MainActor
struct ReadrPDFViewportOwnershipTests {
    @Test func productionBoundViewRemainsWeakAfterDeferredWork() async throws {
        let connection = ReadrPDFViewConnection()
        weak var weakView: ReadrPDFViewportView?
        autoreleasepool {
            let view = makeView(document: makeDocument(pageCount: 1))
            weakView = view
            connection.connect(view)
            view.viewportConnection = connection
            #expect(connection.pdfView === view)
            #expect(view.viewportConnection === connection)
        }
        // Match the existing native connection control's deadline. Do not
        // disconnect or clear the document to manufacture a release.
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while weakView != nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(weakView == nil)
        #expect(connection.pdfView == nil)
    }

    @Test func productionDismantleClearsTheWeakViewportAndThumbnailTarget() {
        let document = makeDocument(pageCount: 1)
        let view = makeView(document: document)
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        view.viewportConnection = connection
        let coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        coordinator.pdfView = view
        coordinator.viewConnection = connection
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        #expect(strip.pdfView === view)

        PDFViewBridge.dismantleUIView(view, coordinator: coordinator)

        #expect(coordinator.isDismantled)
        #expect(connection.pdfView == nil)
        #expect(view.viewportConnection == nil)
        #expect(view.document === document)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)
        #expect(strip.pdfView == nil)
    }

    @Test func staleProductionBridgeCannotDetachTheNewReader() {
        let first = makeView(document: makeDocument(pageCount: 1))
        let secondDocument = makeDocument(pageCount: 3)
        let second = makeView(document: secondDocument)
        let connection = ReadrPDFViewConnection()
        connection.connect(first)
        first.viewportConnection = connection
        let oldCoordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        oldCoordinator.pdfView = first
        oldCoordinator.viewConnection = connection
        let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: connection.pdfView)
        defer { ReadrPDFThumbnailStrip.disconnect(strip) }
        connection.connect(second)
        second.viewportConnection = connection
        let newIdentity = connection.documentIdentity

        PDFViewBridge.dismantleUIView(first, coordinator: oldCoordinator)
        ReadrPDFThumbnailStrip.synchronize(strip, with: connection.pdfView)

        #expect(oldCoordinator.isDismantled)
        #expect(first.viewportConnection == nil)
        #expect(connection.pdfView === second)
        #expect(second.viewportConnection === connection)
        #expect(connection.documentIdentity == newIdentity)
        #expect(strip.pdfView === second)
        #expect(strip.pdfView?.document === secondDocument)
    }

    private func makeDocument(pageCount: Int) -> PDFDocument {
        let document = PDFDocument()
        for index in 0..<pageCount {
            let page = PDFPage()
            page.setBounds(CGRect(x: 0, y: 0, width: 612, height: 792), for: .mediaBox)
            document.insert(page, at: index)
        }
        return document
    }

    private func makeView(document: PDFDocument) -> ReadrPDFViewportView {
        let view = ReadrPDFViewportView(frame: CGRect(x: 0, y: 0, width: 612, height: 792))
        view.autoScales = false
        view.displayMode = .singlePageContinuous
        view.document = document
        return view
    }
}

#endif

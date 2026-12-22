#if canImport(UIKit)
import Foundation
import PDFKit
import QuartzCore
import Testing
import UIKit
@testable import vreader

/// Native PDFKit geometry on a mounted UIKit view. The real app's pinch,
/// thumbnail toggle and rotation remain a separate required UI acceptance.
@Suite("Readr PDF manual viewport survives presentation geometry", .serialized) @MainActor
struct ReadrPDFViewportGeometryTests {
    @Test func sizeRoundTripsRetainTheActualLinkPointZoomAndSelection() async throws {
        try await withFixture { fixture in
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
    }

    @Test func widerScrollablePageRetainsVisibleAnchorAndReleasesExtraRange() async throws {
        try await withFixture { fixture in
            let view = fixture.view
            let scroll = try #require(view.nativePresentationPanGestureRecognizer?.view as? UIScrollView)
            let frame = view.frame
            let originalInset = scroll.contentInset
            let anchor = fixture.linkFrame
            let offset = scroll.contentOffset.x
            try #require(offset > 2)
            // Still scrollable, but the original offset is beyond the new right edge.
            view.frame.size.width = scroll.contentSize.width - offset / 2
            view.layoutIfNeeded()
            await Task.yield()
            fixture.window.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, anchor)
            view.frame = frame
            view.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, anchor)
            #expect(scroll.contentInset == originalInset)
        }
    }

    @Test func temporarilyFittingWidthPreservesManualOriginAndResume() async throws {
        try await withFixture { fixture in
            let view = fixture.view
            let frame = view.frame
            let link = fixture.linkFrame
            let before = try #require(view.capturePresentationResume())
            // Wider than even the widest (612 pt) page at the fixture's manual zoom.
            view.frame.size.width = 1600
            view.layoutIfNeeded()
            try #require(abs(fixture.linkFrame.minX - link.minX) > 1)
            let wide = try #require(view.capturePresentationResume())
            #expect(abs(wide.pointX - before.pointX) < 0.25)
            view.frame = frame
            view.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, link)
            let after = try #require(view.capturePresentationResume())
            #expect(abs(after.pointX - before.pointX) < 0.25)
        }
    }

    @Test func nativeStripRecreationRetainsTheActualWithinPagePoint() async throws {
        try await withFixture { fixture in
            let anchor = fixture.linkFrame
            for _ in 0..<3 {
                let strip = fixture.makeStrip(pdfView: fixture.view)
                #expect(strip.pdfView === fixture.view)
                #expect(strip.thumbnailSize == CGSize(width: 18, height: 26))
                expectSameRect(fixture.linkFrame, anchor)
                ReadrPDFThumbnailStrip.disconnect(strip)
                #expect(strip.pdfView == nil)
                expectSameRect(fixture.linkFrame, anchor)
            }
        }
    }

    @Test func laterSamePageNavigationIsNeverReplayedOverByAnOldResize() async throws {
        try await withFixture { fixture in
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
    }

    @Test func documentReplacementAndDismantlingCancelTheCapturedViewport() async throws {
        try await withFixture { fixture in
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
    }

    @Test func automaticFitRemainsOwnedByPDFKit() async throws {
        try await withFixture { fixture in
            fixture.view.autoScales = true
            fixture.view.frame.size = CGSize(width: 500, height: 734)
            fixture.view.layoutIfNeeded()
            #expect(fixture.view.autoScales)
            #expect(fixture.view.document === fixture.document)
        }
    }


    /// The earlier strip case only assigns pdfView on an unmounted strip.
    /// This case adds actual UIWindow attachment and deferred native layout.
    /// Public PDFView navigation below is not a replacement for the UI tap gate.
    @Test func mountedNativeStripRoundTripKeepsPointAndPermitsLaterNavigation() async throws {
        try await withFixture { fixture in
            let host = try #require(fixture.window.rootViewController?.view)
            let initialStrip = fixture.makeStrip(pdfView: fixture.view)
            initialStrip.frame = CGRect(x: 0, y: 598, width: 860, height: 44)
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
            fixture.view.frame.size.height = 734
            fixture.window.layoutIfNeeded()
            await Task.yield()
            fixture.window.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, anchor)

            // Match the real hidden-to-shown boundary: a fresh native strip is
            // attached, then the PDF surface gives back its 136pt presentation area.
            let restoredStrip = fixture.makeStrip(pdfView: fixture.view)
            restoredStrip.frame = CGRect(x: 0, y: 598, width: 860, height: 44)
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
    }

    /// Keep one original native strip mounted while both sibling widths change.
    /// Each order flushes its first sibling before changing the second; constant
    /// heights isolate width ordering from rotation/window-coordinate changes.
    @Test func mountedNativeStripWidthRoundTripsPreserveAnchorInBothSiblingOrders() async throws {
        try await withFixture { fixture in
            let strip = fixture.makeStrip(pdfView: fixture.connection.pdfView)
            let host = try #require(fixture.window.rootViewController?.view)
            strip.frame = CGRect(x: 0, y: 598, width: 860, height: 44)
            host.addSubview(strip)
            fixture.window.layoutIfNeeded()
            await Task.yield()
            fixture.window.layoutIfNeeded()
            try #require(strip.window === fixture.window)
            try #require(strip.pdfView === fixture.view)
            try #require(fixture.view.currentPage === fixture.page)
            #expect(strip.thumbnailSize == CGSize(width: 18, height: 26))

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
                        #expect(strip.bounds.height == 44)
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
    }

    private func withFixture(
        sourceLocation: SourceLocation = #_sourceLocation,
        _ test: (Fixture) async throws -> Void
    ) async throws {
        var witnesses: [PDFKitFixtureViewWitness] = []
        let result: Result<Void, Error>
        do {
            let fixture = try autoreleasepool { try makeFixture() }
            defer {
                witnesses = fixture.viewWitnesses
                autoreleasepool { fixture.close() }
            }
            try await test(fixture)
            result = .success(())
        } catch {
            result = .failure(error)
        }
        try await drainPDFKitFixtureViews(witnesses, sourceLocation: sourceLocation)
        let retainedTypes = witnesses.compactMap { witness in
            witness.view.map { String(describing: type(of: $0)) }
        }
        if !retainedTypes.isEmpty {
            print("PDF viewport fixture retained after teardown: \(retainedTypes)")
        }
        try result.get()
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
        private var stripWitnesses: [PDFKitFixtureViewWitness] = []
        var linkFrame: CGRect { view.convert(link.bounds, from: page) }
        var viewWitnesses: [PDFKitFixtureViewWitness] {
            [PDFKitFixtureViewWitness(view)] + stripWitnesses
        }

        func makeStrip(pdfView: PDFView?) -> PDFThumbnailView {
            let strip = ReadrPDFThumbnailStrip.makeNativeView(pdfView: pdfView)
            stripWitnesses.append(PDFKitFixtureViewWitness(strip))
            return strip
        }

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
            UIView.performWithoutAnimation {
                window.endEditing(true)
                // Retire preservation before unbinding the strips. Their normal
                // disconnect can settle viewport layout while the reader is mounted.
                view.invalidateViewportPreservation()
                for witness in stripWitnesses {
                    guard let strip = witness.view as? PDFThumbnailView else { continue }
                    if strip.pdfView != nil { ReadrPDFThumbnailStrip.disconnect(strip) }
                    strip.removeFromSuperview()
                }
                if view.currentSelection != nil { view.clearSelection() }
                connection.disconnect(view)
                view.document = nil
                view.removeFromSuperview()
                window.isHidden = true
                window.rootViewController = nil
            }
            CATransaction.flush()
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

/// Exercise the production common owner as well as the unchanged sibling
/// fixtures above. These calls do not stand in for adaptive SwiftUI rotation
/// or an actual native thumbnail touch in the UI acceptance.
@Suite("Readr PDF owned native surface", .serialized) @MainActor
struct ReadrPDFNativeSurfaceTests {
    @Test func controlsOverlayScanWithoutResizingOrInterceptingThumbnailTouches() async throws {
        let fixture = try makeFixture(scanned: true)
        defer { fixture.close() }
        let surface = fixture.surface
        #expect(fixture.page.numberOfCharacters == 0)
        let anchor = fixture.linkFrame
        let original = fixture.view.bounds
        let scale = fixture.view.scaleFactor
        let safe = UIEdgeInsets(top: 0, left: 19, bottom: 34, right: 27)
        let region = surface.bounds.inset(by: safe)
        let layout = ReadrPDFNativeSurfaceView.Layout(bounds: region, footerHeight: 0, showsThumbnails: true)
        for shown in [true, false, true] {
            surface.updatePresentation(showsThumbnails: shown,
                controlsInsets: safe, footerHeight: 0, hidesNativePDF: false)
            surface.layoutIfNeeded()
            await Task.yield()
            fixture.window.layoutIfNeeded()
            let document = fixture.view.convert(fixture.view.bounds, to: surface)
            #expect(document == surface.bounds)
            #expect(fixture.view.bounds == original)
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
            expectSameRect(fixture.linkFrame, anchor)
            // The page is on both sides of the floating strip and below it, and takes its touches.
            for point in [CGPoint(x: region.minX + 4, y: layout.thumbnailFrame.midY),
                          CGPoint(x: region.maxX - 4, y: layout.thumbnailFrame.midY),
                          CGPoint(x: region.midX, y: region.maxY + 10)] {
                #expect(!surface.thumbnailGlass.frame.contains(point) || !shown)
                #expect(try #require(surface.hitTest(point, with: nil)).isDescendant(of: fixture.view))
            }
            #expect(surface.thumbnailGlass.isHidden == !shown)
            if shown {
                let strip = try #require(surface.thumbnailView)
                #expect(surface.thumbnailGlass.effect is UIGlassEffect)
                #expect(layout.thumbnailFrame.contains(surface.thumbnailGlass.frame))
                #expect(surface.thumbnailGlass.frame.contains(strip.frame))
                #expect(strip.frame.height == layout.thumbnailHeight)
                let tap = CGPoint(x: strip.frame.midX, y: strip.frame.midY)
                let target = try #require(surface.hitTest(tap, with: nil))
                #expect(target.isDescendant(of: strip))
            } else {
                #expect(surface.thumbnailView == nil)
            }
        }
    }

    /// Two pages in view: closing the strip must not move to the top of the current one.
    @Test func closingTheStripKeepsAFittedPageBetweenTwoPages() async throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let view = fixture.view
        view.viewportClearance = ReaderViewportClearance(top: 80, bottom: 20)
        view.autoScales = true
        fixture.surface.layoutIfNeeded()
        func scroll(in root: UIView) -> UIScrollView? {
            if let found = root as? UIScrollView, found.contentSize.height > root.bounds.height { return found }
            for child in root.subviews { if let found = scroll(in: child) { return found } }
            return nil
        }
        let document = try #require(scroll(in: view))
        let second = view.convert(fixture.page.bounds(for: .mediaBox), from: fixture.page)
        document.contentOffset.y += second.minY - view.bounds.height * 0.4
        view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        #expect(view.currentPage === fixture.page)
        let offset = document.contentOffset.y
        for shown in [false, true, false] {
            fixture.surface.updatePresentation(showsThumbnails: shown, footerHeight: 0, hidesNativePDF: false)
            fixture.surface.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(500))
            #expect(abs(document.contentOffset.y - offset) < 1, "strip shown: \(shown)")
        }
        // PDFKit's strip asks for the page already in view while it lays itself out.
        fixture.surface.updatePresentation(showsThumbnails: true, footerHeight: 0, hidesNativePDF: false)
        fixture.surface.layoutIfNeeded()
        view.go(to: fixture.page)
        #expect(abs(document.contentOffset.y - offset) < 1)
        view.openPage(fixture.page)
        #expect(document.contentOffset.y > offset + 40)
    }

    @Test func ownedSurfaceKeepsPointThroughFooterStripAndSizeChanges() async throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let originalStrip = try #require(fixture.surface.thumbnailView)
        let selection = try #require(fixture.page.selection(for: NSRange(location: 0, length: 5)))
        fixture.view.setCurrentSelection(selection, animate: false)
        let selected = fixture.view.currentSelection?.string
        let anchor = fixture.linkFrame
        let scale = fixture.view.scaleFactor
        let identity = fixture.connection.documentIdentity

        // Neither footer nor the 44pt thumbnail overlay consumes document height.
        // Collapse disconnects the old strip; show recreates only that child.
        // The PDF/document stay mounted while portrait changes BOTH sizes.
        let presentations: [(CGSize, CGFloat, Bool)] = [
            (CGSize(width: 860, height: 714), 0, false),
            (CGSize(width: 860, height: 714), 0, true),
            (CGSize(width: 860, height: 798), 84, true),
            (CGSize(width: 500, height: 1104), 84, true),
            (CGSize(width: 860, height: 798), 84, true),
            (CGSize(width: 860, height: 714), 0, true)
        ]
        for (size, footer, shown) in presentations {
            let previousStrip = fixture.surface.thumbnailView
            fixture.surface.updatePresentation(showsThumbnails: shown, footerHeight: footer,
                hidesNativePDF: false)
            fixture.surface.frame.size = size
            for settledPass in 0..<4 {
                if settledPass > 0 { await Task.yield() }
                fixture.window.layoutIfNeeded()
                fixture.surface.layoutIfNeeded()
                expectSameRect(fixture.linkFrame, anchor)
                #expect(fixture.surface.pdfView === fixture.view)
                #expect(fixture.view.bounds.width == size.width)
                #expect(fixture.view.bounds.height == size.height)
                if shown {
                    let strip = try #require(fixture.surface.thumbnailView)
                    if let previousStrip {
                        #expect(strip === previousStrip)
                    } else {
                        #expect(strip !== originalStrip)
                    }
                    #expect(strip.pdfView === fixture.view)
                    #expect(strip.window === fixture.window)
                    #expect(!strip.isHidden)
                    #expect(strip.isUserInteractionEnabled)
                    #expect(!strip.accessibilityElementsHidden)
                    #expect(strip.thumbnailSize == CGSize(width: 18, height: 26))
                    // The strip floats in a capsule, clear of the screen edges.
                    let inset = ReadrPDFNativeSurfaceView.Layout.capsuleMargin
                        + ReadrPDFNativeSurfaceView.Layout.capsulePadding
                    #expect(strip.bounds.size == CGSize(width: size.width - 2 * inset, height: 44))
                    let pdfRect = fixture.view.convert(fixture.view.bounds, to: fixture.window)
                    let stripRect = strip.convert(strip.bounds, to: fixture.window)
                    #expect(abs(stripRect.maxY - pdfRect.maxY) < 0.5)
                    #expect(pdfRect.contains(stripRect))
                } else {
                    #expect(fixture.surface.thumbnailView == nil)
                    #expect(previousStrip?.pdfView == nil)
                    #expect(previousStrip?.superview == nil)
                    #expect(fixture.view.attachedThumbnailView == nil)
                }
                #expect(fixture.connection.pdfView === fixture.view)
                #expect(fixture.connection.documentIdentity == identity)
                #expect(fixture.view.document === fixture.document)
                #expect(fixture.view.currentPage === fixture.page)
                #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
                #expect(!fixture.view.autoScales)
                #expect(fixture.view.currentSelection?.string == selected)
            }
        }
        let strip = try #require(fixture.surface.thumbnailView)

        // Same-size layout must never replay an earlier structural anchor over
        // intentional same-page movement, or over later native page selection.
        fixture.view.clearSelection()
        let pageBounds = fixture.page.bounds(for: .mediaBox)
        let destination = PDFDestination(page: fixture.page,
            at: CGPoint(x: pageBounds.minX + 64, y: pageBounds.maxY - 140))
        destination.zoom = scale
        fixture.view.go(to: destination)
        fixture.window.layoutIfNeeded()
        let navigated = fixture.linkFrame
        #expect(abs(navigated.minY - anchor.minY) > 20)
        for _ in 0..<3 {
            await Task.yield()
            fixture.surface.setNeedsLayout()
            fixture.window.layoutIfNeeded()
            expectSameRect(fixture.linkFrame, navigated)
        }
        let nextPage = try #require(fixture.document.page(at: 2))
        fixture.view.go(to: nextPage)
        for _ in 0..<3 {
            await Task.yield()
            fixture.surface.setNeedsLayout()
            fixture.window.layoutIfNeeded()
            #expect(fixture.view.currentPage === nextPage)
            #expect(strip.selectedPages?.contains { $0 === nextPage } == true)
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
            #expect(fixture.connection.documentIdentity == identity)
        }
    }

    @Test func ownedSurfaceDismantleLeavesTheNewerReaderConnected() throws {
        let fixture = try makeFixture()
        defer { fixture.close() }
        let strip = try #require(fixture.surface.thumbnailView)
        let replacementDocument = try ReadrPDFSelectionFixture.document(texts: ["New reader"])
        let replacement = ReadrPDFViewportView(frame: CGRect(x: 0, y: 0, width: 500, height: 734))
        replacement.document = replacementDocument
        fixture.connection.connect(replacement)
        replacement.viewportConnection = fixture.connection
        let replacementIdentity = fixture.connection.documentIdentity
        defer {
            replacement.invalidateViewportPreservation()
            fixture.connection.disconnect(replacement)
            replacement.document = nil
        }

        PDFViewBridge.dismantleUIView(fixture.surface, coordinator: fixture.coordinator)

        #expect(fixture.coordinator.isDismantled)
        #expect(fixture.surface.thumbnailView == nil)
        #expect(strip.pdfView == nil)
        #expect(strip.superview == nil)
        #expect(fixture.view.viewportConnection == nil)
        #expect(fixture.view.attachedThumbnailView == nil)
        #expect(fixture.view.document === fixture.document)
        #expect(fixture.connection.pdfView === replacement)
        #expect(replacement.viewportConnection === fixture.connection)
        #expect(fixture.connection.documentIdentity == replacementIdentity)
        #expect(replacement.document === replacementDocument)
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
        let surface: ReadrPDFNativeSurfaceView
        let connection: ReadrPDFViewConnection
        let coordinator: PDFViewBridge.Coordinator
        let document: PDFDocument
        let page: PDFPage
        let link: PDFAnnotation
        var view: ReadrPDFViewportView { surface.pdfView }
        var linkFrame: CGRect { view.convert(link.bounds, from: page) }

        init(window: UIWindow, surface: ReadrPDFNativeSurfaceView,
             connection: ReadrPDFViewConnection, coordinator: PDFViewBridge.Coordinator,
             document: PDFDocument, page: PDFPage, link: PDFAnnotation) {
            self.window = window
            self.surface = surface
            self.connection = connection
            self.coordinator = coordinator
            self.document = document
            self.page = page
            self.link = link
        }

        func close() {
            PDFViewBridge.dismantleUIView(surface, coordinator: coordinator)
            view.document = nil
            surface.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private func makeFixture(scanned: Bool = false) throws -> Fixture {
        let document: PDFDocument
        if scanned {
            let frame = CGRect(x: 0, y: 0, width: 612, height: 792)
            let data = UIGraphicsPDFRenderer(bounds: frame).pdfData { pdf in
                let bitmap = UIGraphicsImageRenderer(bounds: frame).image { context in
                    UIColor.darkGray.setFill()
                    context.fill(frame)
                    UIColor.white.setFill()
                    for y in stride(from: 0, to: 792, by: 9) {
                        context.fill(CGRect(x: 0, y: CGFloat(y), width: 612, height: 3))
                    }
                }
                for _ in 0..<3 {
                    pdf.beginPage()
                    bitmap.draw(in: frame)
                }
            }
            document = try #require(PDFDocument(data: data))
        } else {
            document = try ReadrPDFSelectionFixture.document(
                texts: ["Previous source", "Native owned surface text", "Destination source"])
        }
        let page = try #require(document.page(at: 1))
        let destinationPage = try #require(document.page(at: 2))
        // The scanned page is 792 points tall and the text page 640: the same distance from the top.
        let link = PDFAnnotation(bounds: CGRect(x: 180, y: scanned ? 552 : 400, width: 160, height: 30),
                                 forType: .link, withProperties: nil)
        link.destination = PDFDestination(page: destinationPage, at: CGPoint(x: 0, y: 600))
        page.addAnnotation(link)
        let view = ReadrPDFViewportView(frame: CGRect(x: 0, y: 0, width: 860, height: 598))
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        view.autoScales = false
        view.minScaleFactor = 0.25
        view.maxScaleFactor = 8
        view.scaleFactor = 2.183391495869619
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        view.viewportConnection = connection
        // The owner receives a new unmounted native view, as the bridge does;
        // no native child is harvested from a SwiftUI representable.
        try #require(view.superview == nil)
        let surface = ReadrPDFNativeSurfaceView(pdfView: view)
        surface.frame = CGRect(x: 0, y: 0, width: 860, height: 714)
        surface.updatePresentation(showsThumbnails: true, footerHeight: 0,
            hidesNativePDF: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1200, height: 1200))
        let controller = UIViewController()
        window.rootViewController = controller
        controller.view.addSubview(surface)
        window.isHidden = false
        window.layoutIfNeeded()
        surface.layoutIfNeeded()
        let coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        coordinator.pdfView = view
        coordinator.viewConnection = connection
        let fixture = Fixture(window: window, surface: surface, connection: connection,
            coordinator: coordinator, document: document, page: page, link: link)
        do {
            let pageBounds = page.bounds(for: .mediaBox)
            let target = PDFDestination(page: page,
                at: CGPoint(x: pageBounds.minX + 48, y: pageBounds.maxY - 64))
            target.zoom = view.scaleFactor
            view.go(to: target)
            window.layoutIfNeeded()
            try #require(view.currentPage === page)
            try #require(view.bounds.intersects(fixture.linkFrame))
            try #require(surface.thumbnailView?.pdfView === view)
        } catch {
            fixture.close()
            throw error
        }
        return fixture
    }
}


/// Real PDFKit views and a new document/connection per reopen. These are
/// additive gates; none of the original geometry/ownership bodies change.
@Suite("Readr PDF device-local presentation resume", .serialized) @MainActor
struct ReadrPDFPresentationResumeTests {
    @Test func nativeRecordPreservesTextResumeAndRejectsAnotherCanonicalPage() throws {
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let textKey = "readrPDFSourceResume." + ReadrPDFSourceDigest.sha256("source-A")
        let originalTextRecord = try JSONSerialization.data(withJSONObject: [
            "fingerprint": "source-A", "page": 1, "textSHA256": "existing-text-digest",
            "offsetUTF16": 7
        ])
        defaults.set(originalTextRecord, forKey: textKey)
        let value = ReadrPDFPresentationResume(pageIndex: 1, pageCount: 3,
            pointX: 48, pointY: 700, scaleFactor: 2.18, autoScales: false, displayBox: 1)
        ReadrPDFSourceResumeStore(defaults: defaults).saveNativePresentation(value, fingerprint: "source-A")
        let reopenedDefaults = try #require(UserDefaults(suiteName: name))
        let reopened = ReadrPDFSourceResumeStore(defaults: reopenedDefaults)
        #expect(reopened.nativePresentation(fingerprint: "source-A", canonicalPage: 1) == value)
        #expect(reopened.nativePresentation(fingerprint: "source-A", canonicalPage: 2) == nil)
        #expect(reopened.nativePresentation(fingerprint: "source-B", canonicalPage: 1) == nil)
        #expect(reopenedDefaults.data(forKey: textKey) == originalTextRecord)
        let invalid = ReadrPDFPresentationResume(pageIndex: 1, pageCount: 3,
            pointX: .nan, pointY: 700, scaleFactor: 2.18, autoScales: false, displayBox: 1)
        reopened.saveNativePresentation(invalid, fingerprint: "source-A")
        #expect(reopened.nativePresentation(fingerprint: "source-A", canonicalPage: 1) == value)
    }

    @Test func freshDocumentRestoresManualScaleAndActualPagePointAfterBackgroundSave() async throws {
        let observation = ResumeObservation(method: "freshDocumentRestoresManualScaleAndActualPagePointAfterBackgroundSave")
        Self.activeResumeObservation = observation
        defer {
            if Self.activeResumeObservation === observation { Self.activeResumeObservation = nil }
        }
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let data = try documentData()
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        observation.checkpoint("first.before.resolve", fixture: first)
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        observation.checkpoint("first.after.resolve", fixture: first)
        first.manualPlace()
        let anchor = first.point
        observation.checkpoint("first.before.capture", fixture: first, actual: anchor, pointSource: "original.anchor")
        let value = try #require(first.view.capturePresentationResume())
        observation.checkpoint("first.after.capture", fixture: first, actual: first.point, expected: anchor, value: value, pointSource: "additional.public.convert")
        try #require(value.pageIndex == 1)
        let oldIdentity = first.connection.documentIdentity
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        observation.checkpoint("first.after.background.save", fixture: first, value: value)
        #expect(first.store.nativePresentation(fingerprint: first.fingerprint, canonicalPage: 1) == value)
        first.close()

        let freshDefaults = try #require(UserDefaults(suiteName: name))
        let second = try makeFixture(data: data, defaults: freshDefaults)
        defer { second.close() }
        #expect(second.document !== first.document)
        #expect(second.connection.documentIdentity != oldIdentity)
        observation.checkpoint("second.before.resolve", fixture: second, expected: anchor, value: value)
        second.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        observation.checkpoint("second.after.resolve.before.layout", fixture: second, expected: anchor)
        second.surface.layoutIfNeeded()
        observation.checkpoint("second.after.layout", fixture: second, expected: anchor)
        for _ in 0..<3 {
#if DEBUG
            observation.recordCachedBoundary("original.checks.begin")
#endif
            #expect(second.view.currentPage === second.page)
#if DEBUG
            observation.recordCachedBoundary("original.currentPage.check.complete")
#endif
            #expect(!second.view.autoScales)
#if DEBUG
            observation.recordCachedBoundary("original.autoScales.check.complete")
#endif
            #expect(abs(Double(second.view.scaleFactor) - value.scaleFactor) < 0.001)
#if DEBUG
            observation.recordCachedBoundary("original.scaleFactor.check.complete")
#endif
            expectPoint(second.point, anchor)
            await Task.yield()
            second.window.layoutIfNeeded()
            observation.checkpoint("second.after.yield.window.layout", fixture: second, expected: anchor)
        }
    }

    @Test(arguments: [false, true])
    func constrainedReopenKeepsOriginUnlessUserNavigates(navigate: Bool) async throws {
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let linkBounds = CGRect(x: 180, y: 400, width: 160, height: 30)
        let source = try ReadrPDFSelectionFixture.document(
            texts: ["Previous", "Resume source", "Next"], link: (1, linkBounds, 2))
        let data = try #require(source.dataRepresentation())
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        first.manualPlace()
        let link = try #require(first.page.annotations.first { $0.destination != nil })
        try #require(link.destination?.page === first.document.page(at: 2))
        try #require(link.bounds == linkBounds)
        let original = first.view.convert(link.bounds, from: first.page)
        let value = try #require(first.view.capturePresentationResume())
        first.surface.frame.size.width = 1600
        first.surface.layoutIfNeeded()
        first.close()
        let fresh = try makeFixture(data: data, defaults: defaults, width: 1600)
        defer { fresh.close() }
        #expect(fresh.store.nativePresentation(fingerprint: fresh.fingerprint, canonicalPage: 1) == value)
        fresh.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        fresh.surface.layoutIfNeeded()
        await Task.yield()
        for event in [Notification.Name.PDFViewChangedHistory, .PDFViewScaleChanged,
                      .PDFViewPageChanged, .PDFViewSelectionChanged] {
            NotificationCenter.default.post(name: event, object: fresh.view)
        }
        try #require(!fresh.view.autoScales)
        try #require(abs(fresh.point.x - original.minX) > 1)
        #expect(fresh.view.capturePresentationResume() == value)
        if navigate {
            let destination = PDFDestination(page: fresh.page, at: CGPoint(x: 64, y: 470))
            destination.zoom = fresh.view.scaleFactor
            fresh.view.go(to: destination)
            fresh.view.layoutIfNeeded()
        }
        let widePoint = fresh.point
        fresh.surface.frame.size.width = 860
        fresh.surface.layoutIfNeeded()
        let restored = try #require(fresh.page.annotations.first { $0.destination != nil })
        #expect(restored.destination?.page === fresh.document.page(at: 2))
        #expect(fresh.view.currentPage === fresh.page)
        #expect(abs(Double(fresh.view.scaleFactor) - value.scaleFactor) < 0.001)
        if navigate {
            #expect(abs(fresh.point.y - widePoint.y) < 0.5)
            #expect(abs(fresh.point.y - original.maxY) > 1)
        } else {
            let rect = fresh.view.convert(restored.bounds, from: fresh.page)
            expectPoint(rect.origin, original.origin)
            expectPoint(CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: original.maxX, y: original.maxY))
        }
    }

    @Test func automaticFitUsesTheNewLayoutAndLaterNativeNavigationStaysFree() async throws {
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let data = try documentData()
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        let original = try #require(first.view.capturePresentationResume())
        try #require(original.autoScales)
        try #require(original.pageIndex == 1)
        first.close() // Production dismantle saves before disconnecting.

        let second = try makeFixture(data: data, defaults: defaults, width: 500)
        defer { second.close() }
        let newFit = second.view.scaleFactor
        try #require(abs(Double(newFit) - original.scaleFactor) > 0.01)
        second.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        second.surface.layoutIfNeeded()
        #expect(second.view.autoScales)
        #expect(abs(second.view.scaleFactor - newFit) < 0.001)
        let destination = try #require(second.document.page(at: 2))
        second.view.go(to: destination)
        second.window.layoutIfNeeded()
        let point = second.view.convert(CGPoint(x: 180, y: 400), from: destination)
        for _ in 0..<3 {
            await Task.yield()
            second.surface.setNeedsLayout()
            second.window.layoutIfNeeded()
            #expect(second.view.currentPage === destination)
            expectPoint(second.view.convert(CGPoint(x: 180, y: 400), from: destination), point)
        }
    }

    @Test(arguments: [false, true])
    func pendingResumeCannotReplayOverNewPageOrSamePageNavigation(samePage: Bool) async throws {
        let observation = ResumeObservation(method: "pendingResumeCannotReplayOverNewPageOrSamePageNavigation", samePage: samePage)
        Self.activeResumeObservation = observation
        defer {
            if Self.activeResumeObservation === observation { Self.activeResumeObservation = nil }
        }
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let data = try documentData()
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        first.manualPlace()
        let savedScale = first.view.scaleFactor
        observation.checkpoint("pending.first.before.close", fixture: first)
        first.close()
        let second = try makeFixture(data: data, defaults: defaults)
        defer { second.close() }
        observation.checkpoint("pending.second.before.resolve", fixture: second)
        second.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        observation.checkpoint("pending.second.after.resolve", fixture: second)
        let target = try #require(second.document.page(at: samePage ? 1 : 2))
        let destination = PDFDestination(page: target, at: CGPoint(x: 80, y: 400))
        destination.zoom = second.view.scaleFactor
        observation.checkpoint("pending.before.navigation", fixture: second)
        second.view.go(to: destination) // Actual PDFKit history/page notifications.
        second.view.layoutIfNeeded()
        let scale = second.view.scaleFactor
        let point = second.view.convert(CGPoint(x: 180, y: 400), from: target)
        observation.checkpoint("pending.after.navigation.layout.before.apply", fixture: second, actual: point, expected: point, pointSource: "original.navigation.point")
        try #require(abs(scale - savedScale) > 0.01)
        second.coordinator.applyNativePresentationIfReady()
        observation.checkpoint("pending.after.apply.before.layout", fixture: second, expected: point)
        for _ in 0..<3 {
            second.surface.layoutIfNeeded()
            observation.checkpoint("pending.after.observation.layout", fixture: second, expected: point)
#if DEBUG
            observation.recordCachedBoundary("original.checks.begin")
#endif
            #expect(second.view.currentPage === target)
#if DEBUG
            observation.recordCachedBoundary("original.currentPage.check.complete")
#endif
            #expect(abs(second.view.scaleFactor - scale) < 0.001)
#if DEBUG
            observation.recordCachedBoundary("original.scaleFactor.check.complete")
#endif
            expectPoint(second.view.convert(CGPoint(x: 180, y: 400), from: target), point)
            await Task.yield()
            observation.checkpoint("pending.after.observation.yield", fixture: second, expected: point)
        }
    }

    @Test func unmountedOrReplacedDocumentCannotConsumeTheOldPresentation() throws {
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fixture = try makeFixture(data: documentData(), defaults: defaults, mounted: false)
        defer { fixture.close() }
        let saved = ReadrPDFPresentationResume(pageIndex: 1, pageCount: 3,
            pointX: 48, pointY: 700, scaleFactor: 2.18, autoScales: false, displayBox: 1)
        fixture.store.saveNativePresentation(saved, fingerprint: fixture.fingerprint)
        fixture.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        fixture.coordinator.applyNativePresentationIfReady()
        #expect(fixture.view.autoScales)
        #expect(!fixture.view.restorePresentationResume(saved))
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["Different native document"])
        fixture.view.document = replacement
        fixture.connection.connect(fixture.view)
        fixture.mount()
        fixture.coordinator.applyNativePresentationIfReady()
        #expect(fixture.view.document === replacement)
        #expect(fixture.view.autoScales)
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == saved)
    }

    @Test func detachCaptureRequiresResolvedVisibleSameDocumentAndCanonicalPage() throws {
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fixture = try makeFixture(data: documentData(), defaults: defaults)
        defer { fixture.close() }
        fixture.manualPlace()
        fixture.coordinator.saveNativePresentation()
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == nil)
        fixture.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        fixture.view.accessibilityElementsHidden = true
        fixture.coordinator.saveNativePresentation()
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == nil)
        fixture.view.accessibilityElementsHidden = false
        let expected = try #require(fixture.view.capturePresentationResume())
        fixture.surface.removeFromSuperview() // Actual willMove(toWindow: nil), before disconnect.
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == expected)
        fixture.mount()
        let replacement = try ReadrPDFSelectionFixture.document(texts: ["Other previous", "Other source", "Other next"])
        fixture.view.document = replacement
        fixture.connection.connect(fixture.view)
        fixture.view.go(to: try #require(replacement.page(at: 1)))
        fixture.window.layoutIfNeeded()
        fixture.coordinator.saveNativePresentation()
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == expected,
            "A replacement document cannot reuse the old book's save permission")
        fixture.close()
        fixture.coordinator.saveNativePresentation()
        #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == expected)
        #expect(fixture.connection.pdfView == nil)
        #expect(fixture.surface.onNativeLayout == nil)
        #expect(fixture.surface.onWillLeaveWindow == nil)
    }

    @Test func clampedInitialResumeRollsBackWithoutReplacingCacheOrCanonicalPage() async throws {
        let observation = ResumeObservation(method: "clampedInitialResumeRollsBackWithoutReplacingCacheOrCanonicalPage")
        Self.activeResumeObservation = observation
        defer {
            if Self.activeResumeObservation === observation { Self.activeResumeObservation = nil }
        }
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fixture = try makeFixture(data: documentData(), defaults: defaults)
        defer { fixture.close() }
        let before = fixture.point
        let scale = fixture.view.scaleFactor
        observation.checkpoint("clamped.original.presentation", fixture: fixture, actual: before, expected: before, pointSource: "original.before")
        let impossible = ReadrPDFPresentationResume(pageIndex: 1, pageCount: 3,
            pointX: -1_000_000, pointY: -1_000_000, scaleFactor: 2.18,
            autoScales: false, displayBox: Int(fixture.view.displayBox.rawValue))
        try #require(impossible.isValid) // Finite JSON can still be unreachable by native scrolling.
        fixture.store.saveNativePresentation(impossible, fingerprint: fixture.fingerprint)
        observation.checkpoint("clamped.before.resolve", fixture: fixture, expected: before, value: impossible)
        fixture.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        observation.checkpoint("clamped.after.resolve.before.layout", fixture: fixture, expected: before, value: impossible)
        fixture.surface.layoutIfNeeded()
        observation.checkpoint("clamped.after.layout", fixture: fixture, expected: before, value: impossible)
        for _ in 0..<3 {
#if DEBUG
            observation.recordCachedBoundary("original.checks.begin")
#endif
            #expect(fixture.view.currentPage === fixture.page)
#if DEBUG
            observation.recordCachedBoundary("original.currentPage.check.complete")
#endif
            #expect(fixture.view.autoScales)
#if DEBUG
            observation.recordCachedBoundary("original.autoScales.check.complete")
#endif
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
#if DEBUG
            observation.recordCachedBoundary("original.scaleFactor.check.complete")
#endif
            expectPoint(fixture.point, before)
            #expect(fixture.coordinator.viewModel?.currentPageIndex == 1)
            fixture.coordinator.saveNativePresentation()
            #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == impossible)
            await Task.yield()
            fixture.window.layoutIfNeeded()
            observation.checkpoint("clamped.after.yield.window.layout", fixture: fixture, expected: before)
        }
    }

    private func expectPoint(_ actual: CGPoint, _ expected: CGPoint,
                             sourceLocation: SourceLocation = #_sourceLocation) {
#if DEBUG
        Self.activeResumeObservation?.recordCachedBoundary("point.arguments.complete")
#endif
        #expect(abs(actual.x - expected.x) < 0.5, sourceLocation: sourceLocation)
        #expect(abs(actual.y - expected.y) < 0.5, sourceLocation: sourceLocation)
        Self.activeResumeObservation?.compared(actual: actual, expected: expected)
    }

    private func documentData() throws -> Data {
        let document = try ReadrPDFSelectionFixture.document(texts: ["Previous", "Resume source", "Next"])
        return try #require(document.dataRepresentation())
    }

    // Diagnostic-only stdout records for the three original failing methods.
    // The suite is already serialized; the active context and its fixture are
    // weak, so observations cannot keep a PDF view/document alive after a test.
    private static weak var activeResumeObservation: ResumeObservation?

    @MainActor private final class ResumeObservation {
        private let invocation = UUID().uuidString
        private let method: String
        private let samePage: Bool?
        private weak var fixture: Fixture?
        private var phase = "unset"
        private var sequence = 0
        private var comparison = 0
        private var emittedCap = false
        private let eventLimit = 32
        private let byteLimit = 8192
#if DEBUG
        private var snapshotKeys: Set<String> = []
        private let snapshotLimit = 4
        private let snapshotByteLimit = 524_288
        private let snapshotPhases: Set<String> = [
            "first.after.capture", "second.after.resolve.before.layout", "second.after.layout",
            "pending.after.navigation.layout.before.apply", "pending.after.apply.before.layout",
            "pending.after.observation.layout", "clamped.after.resolve.before.layout", "clamped.after.layout"
        ]
#endif

        init(method: String, samePage: Bool? = nil) {
            self.method = method
            self.samePage = samePage
        }

#if DEBUG
        func recordCachedBoundary(_ boundary: String) {
            guard comparison == 0,
                  phase == "second.after.layout"
                    || phase == "pending.after.observation.layout"
                    || phase == "clamped.after.layout" else { return }
            fixture?.view.recordViewportDiagnostic("resume.test.sync." + boundary)
        }
#endif
        func checkpoint(_ phase: String, fixture: Fixture,
                        actual: CGPoint? = nil, expected: CGPoint? = nil,
                        value: ReadrPDFPresentationResume? = nil,
                        pointSource: String = "not_sampled") {
            self.fixture = fixture
            self.phase = phase
            emit(event: "checkpoint", actual: actual, expected: expected,
                 value: value, pointSource: pointSource)
        }

        func compared(actual: CGPoint, expected: CGPoint) {
            comparison += 1
            // These are the exact arguments already evaluated by expectPoint.
            // No additional PDF coordinate conversion is used for comparisons.
#if DEBUG
            // Both original assertions already consumed these point values.
            // Refresh only the recorder's weak cached UIKit references before
            // emit reads public PDF state and serializes the cached snapshot.
            fixture?.view.recordViewportDiagnostic("resume.test.after-original-comparison",
                measurements: ["comparison": Double(comparison)])
#endif
            emit(event: "original.point.comparison", actual: actual, expected: expected,
                 value: nil, pointSource: "original.expectPoint.arguments")
        }

        private func emit(event: String, actual: CGPoint?, expected: CGPoint?,
                          value: ReadrPDFPresentationResume?, pointSource: String) {
            guard sequence < eventLimit else {
                if !emittedCap {
                    emittedCap = true
                    print("READR_PDF_RESUME_DIAGNOSTIC {\"event\":\"event_cap\",\"limit\":32}")
                }
                return
            }
            sequence += 1
            var row: [String: Any] = [
                "schema": 1, "invocation": invocation, "method": method,
                "sequence": sequence, "event": event, "phase": phase,
                "comparison": comparison, "point_source": pointSource,
                "scroll_geometry": "not_sampled_no_documentView_lookup"
            ]
            if let samePage { row["same_page"] = samePage }
            if let actual { row["actual_point"] = point(actual) }
            if let expected { row["target_point"] = point(expected) }
            if let actual, let expected {
                row["signed_delta"] = point(CGPoint(x: actual.x - expected.x,
                                                    y: actual.y - expected.y))
            }
            if let fixture {
                let view = fixture.view
                // Bounded public getters can still perturb PDFKit timing/layout.
                // No layout request, navigation, scroller traversal or write occurs.
#if DEBUG
                recordCachedBoundary("checkpoint.public-read.begin")
#endif
                let page = view.currentPage
#if DEBUG
                recordCachedBoundary("checkpoint.currentPage.complete")
#endif
                let index = page.map { fixture.document.index(for: $0) } ?? NSNotFound
#if DEBUG
                recordCachedBoundary("checkpoint.documentIndex.complete")
#endif
                row["current_page"] = index == NSNotFound ? -1 : index
                row["scale_factor"] = scalar(view.scaleFactor)
#if DEBUG
                recordCachedBoundary("checkpoint.scaleFactor.complete")
#endif
                row["auto_scales"] = view.autoScales
#if DEBUG
                recordCachedBoundary("checkpoint.autoScales.complete")
#endif
                row["view_bounds"] = rect(view.bounds)
                row["view_frame"] = rect(view.frame)
                row["surface_bounds"] = rect(fixture.surface.bounds)
                row["surface_frame"] = rect(fixture.surface.frame)
                row["window_attached"] = view.window != nil
                row["view_identity"] = String(describing: ObjectIdentifier(view))
                row["document_identity"] = String(describing: ObjectIdentifier(fixture.document))
#if DEBUG
                recordCachedBoundary("checkpoint.geometry.complete")
#endif
            }
            if let value {
                row["saved_value"] = [
                    "page_index": value.pageIndex, "page_count": value.pageCount,
                    "point_x": value.pointX, "point_y": value.pointY,
                    "scale_factor": value.scaleFactor, "auto_scales": value.autoScales,
                    "display_box": value.displayBox
                ] as [String: Any]
            }
            guard let data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]),
                  data.count <= byteLimit, let text = String(data: data, encoding: .utf8) else {
                print("READR_PDF_RESUME_DIAGNOSTIC {\"event\":\"encoding_or_byte_limit\",\"limit\":8192}")
                return
            }
            print("READR_PDF_RESUME_DIAGNOSTIC " + text)
#if DEBUG
            emitCachedDiagnosticSnapshot(event: event, originalRow: row)
#endif
        }

#if DEBUG
        // Diagnostic-only export of cached value records. No witness capture,
        // PDFKit getter, coordinate conversion, layout or navigation is added.
        private func emitCachedDiagnosticSnapshot(event: String, originalRow: [String: Any]) {
            let selectedCheckpoint = event == "checkpoint" && snapshotPhases.contains(phase)
            let firstComparison = event == "original.point.comparison" && comparison == 1
            guard selectedCheckpoint || firstComparison else { return }
            let key = event + "|" + phase
            guard !snapshotKeys.contains(key), snapshotKeys.count < snapshotLimit else { return }
            snapshotKeys.insert(key)
            let enabled = ReadrPDFViewportDiagnostic.isEnabled
            var row: [String: Any] = [
                "schema": 1, "method": method, "invocation": invocation,
                "event": event, "phase": phase, "test_sequence": sequence,
                "comparison": comparison, "snapshot_ordinal": snapshotKeys.count,
                "snapshot_limit": snapshotLimit, "snapshot_byte_limit": snapshotByteLimit,
                "trace_enabled": enabled, "state": enabled ? "snapshot_nil" : "disabled"
            ]
            row["view_identity"] = originalRow["view_identity"]
            row["document_identity"] = originalRow["document_identity"]
            if enabled, let snapshot = fixture?.view.viewportDiagnosticSnapshot {
                do {
                    let data = try JSONEncoder().encode(snapshot)
                    row["snapshot_encoded_bytes"] = data.count
                    if data.count <= snapshotByteLimit {
                        row["viewportDiagnostics"] = try JSONSerialization.jsonObject(with: data)
                        row["state"] = "snapshot"
                    } else {
                        row["state"] = "snapshot_byte_limit"
                    }
                } catch {
                    row["state"] = "snapshot_encoding_error"
                }
            }
            var data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            if let encoded = data, encoded.count > snapshotByteLimit {
                row.removeValue(forKey: "viewportDiagnostics")
                row["state"] = "record_byte_limit"
                row["record_encoded_bytes"] = encoded.count
                data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
            }
            guard let data, data.count <= snapshotByteLimit,
                  let text = String(data: data, encoding: .utf8) else {
                print("READR_PDF_RESUME_TRACE_SNAPSHOT {\"schema\":1,\"state\":\"envelope_encoding_error\"}")
                return
            }
            print("READR_PDF_RESUME_TRACE_SNAPSHOT " + text)
        }
#endif

        private func scalar(_ value: CGFloat) -> Any {
            if value.isFinite { return Double(value) }
            return String(describing: value)
        }
        private func point(_ value: CGPoint) -> [Any] {
            [scalar(value.x), scalar(value.y)]
        }
        private func rect(_ value: CGRect) -> [Any] {
            [scalar(value.origin.x), scalar(value.origin.y),
             scalar(value.width), scalar(value.height)]
        }
    }

    @MainActor private final class Fixture {
        let window: UIWindow
        let surface: ReadrPDFNativeSurfaceView
        let connection: ReadrPDFViewConnection
        let coordinator: PDFViewBridge.Coordinator
        let document: PDFDocument
        let page: PDFPage
        let store: ReadrPDFSourceResumeStore
        let fingerprint: String
        private var closed = false
        var view: ReadrPDFViewportView { surface.pdfView }
        var point: CGPoint { view.convert(CGPoint(x: 180, y: 400), from: page) }

        init(window: UIWindow, surface: ReadrPDFNativeSurfaceView, connection: ReadrPDFViewConnection,
             coordinator: PDFViewBridge.Coordinator, document: PDFDocument, page: PDFPage,
             store: ReadrPDFSourceResumeStore, fingerprint: String) {
            self.window = window; self.surface = surface; self.connection = connection
            self.coordinator = coordinator; self.document = document; self.page = page
            self.store = store; self.fingerprint = fingerprint
        }

        func mount() {
            window.rootViewController?.view.addSubview(surface)
            window.isHidden = false
            surface.setNeedsLayout()
            window.layoutIfNeeded()
            surface.layoutIfNeeded()
        }

        func manualPlace() {
            view.autoScales = false
            view.minScaleFactor = 0.25
            view.maxScaleFactor = 8
            view.scaleFactor = 2.183391495869619
            let box = page.bounds(for: .mediaBox)
            let destination = PDFDestination(page: page,
                at: CGPoint(x: box.minX + 48, y: box.maxY - 64))
            destination.zoom = view.scaleFactor
            view.go(to: destination)
            window.layoutIfNeeded()
        }

        func close() {
            guard !closed else { return }
            closed = true
            PDFViewBridge.dismantleUIView(surface, coordinator: coordinator)
            view.document = nil
            surface.removeFromSuperview()
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private func makeFixture(data: Data, defaults: UserDefaults,
                             width: CGFloat = 860, mounted: Bool = true) throws -> Fixture {
        let document = try #require(PDFDocument(data: data))
        let page = try #require(document.page(at: 1))
        let view = ReadrPDFViewportView(frame: CGRect(x: 0, y: 0, width: width, height: 598))
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        view.autoScales = true
        let connection = ReadrPDFViewConnection()
        connection.connect(view)
        view.viewportConnection = connection
        let surface = ReadrPDFNativeSurfaceView(pdfView: view)
        surface.frame = CGRect(x: 0, y: 0, width: width, height: 714)
        surface.updatePresentation(showsThumbnails: true, footerHeight: 0,
            hidesNativePDF: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1200, height: 1200))
        window.rootViewController = UIViewController()
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: Int64(data.count), format: .pdf)
        let model = PDFReaderViewModel(bookFingerprint: fingerprint,
            positionStore: MockPositionStore(),
            sessionTracker: ReadingSessionTracker(clock: MockClock(), store: MockSessionStore(),
                deviceId: "native-presentation-test"), deviceId: "native-presentation-test")
        model.documentDidLoad(totalPages: document.pageCount)
        model.pageDidChange(to: 1)
        let store = ReadrPDFSourceResumeStore(defaults: defaults)
        let coordinator = PDFViewBridge.Coordinator(readerToken: UUID())
        coordinator.pdfView = view
        coordinator.viewConnection = connection
        coordinator.viewModel = model
        coordinator.nativePresentationStore = store
        NotificationCenter.default.addObserver(coordinator,
            selector: #selector(PDFViewBridge.Coordinator.pageDidChange(_:)),
            name: .PDFViewPageChanged, object: view)
        coordinator.bindNativePresentation(to: surface)
        let fixture = Fixture(window: window, surface: surface, connection: connection,
            coordinator: coordinator, document: document, page: page, store: store,
            fingerprint: fingerprint.canonicalKey)
        if mounted { fixture.mount() }
        view.go(to: page)
        view.layoutIfNeeded()
        return fixture
    }
}

#endif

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

/// Exercise the production common owner as well as the unchanged sibling
/// fixtures above. These calls do not stand in for adaptive SwiftUI rotation
/// or an actual native thumbnail touch in the UI acceptance.
@Suite("Readr PDF owned native surface", .serialized) @MainActor
struct ReadrPDFNativeSurfaceTests {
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

        // The footer is a real reserved gap before the unchanged 116pt strip.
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
                hidesNativePDF: false, thumbnailBackgroundColor: .white, separatorColor: .gray)
            fixture.surface.frame.size = size
            for settledPass in 0..<4 {
                if settledPass > 0 { await Task.yield() }
                fixture.window.layoutIfNeeded()
                fixture.surface.layoutIfNeeded()
                expectSameRect(fixture.linkFrame, anchor)
                #expect(fixture.surface.pdfView === fixture.view)
                #expect(fixture.view.bounds.width == size.width)
                #expect(fixture.view.bounds.height == size.height - footer - (shown ? 116 : 0))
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
                    #expect(strip.thumbnailSize == CGSize(width: 96, height: 128))
                    #expect(strip.bounds.size == CGSize(width: size.width, height: 116))
                    let pdfRect = fixture.view.convert(fixture.view.bounds, to: fixture.window)
                    let stripRect = strip.convert(strip.bounds, to: fixture.window)
                    #expect(abs(stripRect.minY - pdfRect.maxY - footer) < 0.5)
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

    private func makeFixture() throws -> Fixture {
        let document = try ReadrPDFSelectionFixture.document(
            texts: ["Previous source", "Native owned surface text", "Destination source"])
        let page = try #require(document.page(at: 1))
        let destinationPage = try #require(document.page(at: 2))
        let link = PDFAnnotation(bounds: CGRect(x: 180, y: 400, width: 160, height: 30),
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
            hidesNativePDF: false, thumbnailBackgroundColor: .white, separatorColor: .gray)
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
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let data = try documentData()
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        first.manualPlace()
        let anchor = first.point
        let value = try #require(first.view.capturePresentationResume())
        try #require(value.pageIndex == 1)
        let oldIdentity = first.connection.documentIdentity
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(first.store.nativePresentation(fingerprint: first.fingerprint, canonicalPage: 1) == value)
        first.close()

        let freshDefaults = try #require(UserDefaults(suiteName: name))
        let second = try makeFixture(data: data, defaults: freshDefaults)
        defer { second.close() }
        #expect(second.document !== first.document)
        #expect(second.connection.documentIdentity != oldIdentity)
        second.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        second.surface.layoutIfNeeded()
        for _ in 0..<3 {
            #expect(second.view.currentPage === second.page)
            #expect(!second.view.autoScales)
            #expect(abs(Double(second.view.scaleFactor) - value.scaleFactor) < 0.001)
            expectPoint(second.point, anchor)
            await Task.yield()
            second.window.layoutIfNeeded()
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
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let data = try documentData()
        let first = try makeFixture(data: data, defaults: defaults)
        defer { first.close() }
        first.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        first.manualPlace()
        let savedScale = first.view.scaleFactor
        first.close()
        let second = try makeFixture(data: data, defaults: defaults)
        defer { second.close() }
        second.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        let target = try #require(second.document.page(at: samePage ? 1 : 2))
        let destination = PDFDestination(page: target, at: CGPoint(x: 80, y: 400))
        destination.zoom = second.view.scaleFactor
        second.view.go(to: destination) // Actual PDFKit history/page notifications.
        second.view.layoutIfNeeded()
        let scale = second.view.scaleFactor
        let point = second.view.convert(CGPoint(x: 180, y: 400), from: target)
        try #require(abs(scale - savedScale) > 0.01)
        second.coordinator.applyNativePresentationIfReady()
        for _ in 0..<3 {
            second.surface.layoutIfNeeded()
            #expect(second.view.currentPage === target)
            #expect(abs(second.view.scaleFactor - scale) < 0.001)
            expectPoint(second.view.convert(CGPoint(x: 180, y: 400), from: target), point)
            await Task.yield()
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
        let name = "ReadrPDFPresentationResumeTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fixture = try makeFixture(data: documentData(), defaults: defaults)
        defer { fixture.close() }
        let before = fixture.point
        let scale = fixture.view.scaleFactor
        let impossible = ReadrPDFPresentationResume(pageIndex: 1, pageCount: 3,
            pointX: -1_000_000, pointY: -1_000_000, scaleFactor: 2.18,
            autoScales: false, displayBox: Int(fixture.view.displayBox.rawValue))
        try #require(impossible.isValid) // Finite JSON can still be unreachable by native scrolling.
        fixture.store.saveNativePresentation(impossible, fingerprint: fixture.fingerprint)
        fixture.coordinator.resolveInitialNativePresentation(canonicalPage: 1, isReady: true)
        fixture.surface.layoutIfNeeded()
        for _ in 0..<3 {
            #expect(fixture.view.currentPage === fixture.page)
            #expect(fixture.view.autoScales)
            #expect(abs(fixture.view.scaleFactor - scale) < 0.001)
            expectPoint(fixture.point, before)
            #expect(fixture.coordinator.viewModel?.currentPageIndex == 1)
            fixture.coordinator.saveNativePresentation()
            #expect(fixture.store.nativePresentation(fingerprint: fixture.fingerprint, canonicalPage: 1) == impossible)
            await Task.yield()
            fixture.window.layoutIfNeeded()
        }
    }

    private func expectPoint(_ actual: CGPoint, _ expected: CGPoint,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(actual.x - expected.x) < 0.5, sourceLocation: sourceLocation)
        #expect(abs(actual.y - expected.y) < 0.5, sourceLocation: sourceLocation)
    }

    private func documentData() throws -> Data {
        let document = try ReadrPDFSelectionFixture.document(texts: ["Previous", "Resume source", "Next"])
        return try #require(document.dataRepresentation())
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
            hidesNativePDF: false, thumbnailBackgroundColor: .white, separatorColor: .gray)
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

#if canImport(UIKit) && DEBUG
import PDFKit
import Testing
import UIKit
@testable import vreader

@Suite("Readr PDF native state witness is read only")
@MainActor
struct ReadrPDFNativeStateWitnessTests {
    @Test func observesTheActualPageZoomAndDocumentWithoutNavigating() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["first", "second"])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let first = try #require(ReadrPDFNativeState.capture(connection))
            view.go(to: try #require(document.page(at: 1)))
            view.scaleFactor = 1.75
            let before = view.currentDestination
            let snapshot = try #require(ReadrPDFNativeState.capture(connection))
            #expect(snapshot.pageIndex == 1)
            #expect(snapshot.scaleFactor == Double(view.scaleFactor))
            #expect(snapshot.viewIdentity == first.viewIdentity)
            #expect(snapshot.documentIdentity == first.documentIdentity)
            #expect(snapshot.bounds == view.bounds)
            #expect(view.currentPage === document.page(at: 1))
            #expect(view.currentDestination?.point == before?.point)
            #expect(view.scaleFactor == 1.75)
            connection.disconnect(view)
            #expect(ReadrPDFNativeState.capture(connection) == nil)
        }
    }

    @Test func linkGeometryAndDestinationComeFromTheCurrentNativePage() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["link page", "destination page"])
            let view = views.makeView(document: document)
            let first = try #require(document.page(at: 0))
            let second = try #require(document.page(at: 1))
            let bounds = CGRect(x: 30, y: 35, width: 120, height: 25)
            let annotation = PDFAnnotation(bounds: bounds, forType: .link, withProperties: nil)
            annotation.destination = PDFDestination(page: second, at: CGPoint(x: 0, y: 500))
            first.addAnnotation(annotation)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let snapshot = try #require(ReadrPDFNativeState.capture(connection))
            let link = try #require(snapshot.links.first)
            #expect(snapshot.links.count == 1)
            #expect(link.destinationPageIndex == 1)
            let inView = view.convert(bounds, from: first)
            #expect(link.frameInWindow == view.convert(inView, to: view.window))
            #expect(view.currentPage === first)
            #expect(first.annotations.contains { $0 === annotation })
        }
    }

    @Test func characterCountIsReadFromTheActualTextAndEmptyNativePages() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Real PDF text", ""])
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let textPage = try #require(document.page(at: 0))
            let first = try #require(ReadrPDFNativeState.capture(connection))
            #expect(textPage.numberOfCharacters > 0)
            #expect(first.nativeCharacterCount == textPage.numberOfCharacters)
            let emptyPage = try #require(document.page(at: 1))
            view.go(to: emptyPage)
            let second = try #require(ReadrPDFNativeState.capture(connection))
            #expect(second.nativeCharacterCount == 0)
            #expect(second.pageIndex == 1)
            #expect(view.currentPage === emptyPage)
            #expect(emptyPage.string?.isEmpty != false)
        }
    }
}
#endif

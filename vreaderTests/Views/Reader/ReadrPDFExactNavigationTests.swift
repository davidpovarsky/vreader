#if canImport(UIKit)
import Foundation
import PDFKit
import UIKit
import Testing
@testable import vreader

@Suite("Readr PDF exact range and native outline integration")
@MainActor
struct ReadrPDFExactNavigationTests {
    @Test func secondOccurrenceResolvesItsOwnNativeRangeWithoutChangingUserSelection() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["needle first. needle second."])
            let page = try #require(document.page(at: 0))
            let text = try #require(page.string)
            let range = (text as NSString).range(of: "needle", options: .backwards)
            let view = views.makeView(document: document)
            let original = try #require(page.selection(for: (text as NSString).range(of: "first")))
            view.setCurrentSelection(original, animate: false)
            let selectedBefore = view.currentSelection
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let target = ReadrPDFTextTarget(pageIndex: 0,
                range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
                expectedText: "needle", pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
            let resolved = try #require(ReadrPDFNavigationResolver.selection(for: target, in: connection))
            #expect(resolved.range(at: 0, on: page) == range)
            #expect(resolved.string == "needle")
            #expect(view.currentSelection === selectedBefore)
            #expect(view.document === document)
        }
    }

    @Test func replacementDocumentAndStaleTextRejectTheOldRange() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["needle first."])
            let text = try #require(document.page(at: 0)?.string)
            let range = (text as NSString).range(of: "needle")
            let target = ReadrPDFTextTarget(pageIndex: 0,
                range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
                expectedText: "needle", pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            view.document = try ReadrPDFSelectionFixture.document(texts: ["other source needle"])
            #expect(ReadrPDFNavigationResolver.selection(for: target, in: connection) == nil)
            connection.connect(view)
            #expect(ReadrPDFNavigationResolver.selection(for: target, in: connection) == nil)
        }
    }

    @Test func outlineRetainsGroupingAndSamePageDestinationAndZeroZoom() async throws {
        try await withPDFKitTestViews { views in
            let document = try ReadrPDFSelectionFixture.document(texts: ["Top\n\nLower destination."])
            let page = try #require(document.page(at: 0))
            let root = PDFOutline()
            let group = PDFOutline()
            group.label = "Group"
            let entry = PDFOutline()
            entry.label = "Lower"
            let native = PDFDestination(page: page, at: CGPoint(x: 48, y: 280))
            native.zoom = 0
            entry.action = PDFActionGoTo(destination: native)
            group.insertChild(entry, at: 0)
            root.insertChild(group, at: 0)
            document.outlineRoot = root
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let items = ReadrPDFOutlineSnapshot.items(in: connection)
            #expect(items.map(\.title) == ["Group", "Lower"])
            #expect(items.map(\.depth) == [0, 1])
            #expect(items[0].destination == nil)
            let target = try #require(items[1].destination)
            let restored = try #require(ReadrPDFNavigationResolver.destination(for: target, in: connection))
            #expect(restored.page === page)
            #expect(restored.point == native.point)
            #expect(restored.zoom == 0)

            let other = views.makeView(document: document)
            connection.connect(other)
            defer { connection.disconnect(other) }
            #expect(ReadrPDFNavigationResolver.destination(for: target, in: connection) != nil)
            other.document = try ReadrPDFSelectionFixture.document(texts: ["New document"])
            connection.connect(other)
            #expect(ReadrPDFNavigationResolver.destination(for: target, in: connection) == nil)
        }
    }

    @Test func lockedConnectionPublishesNoReadableSourceUntilTheActualUnlock() async throws {
        try await withPDFKitTestViews { views in
            let original = try ReadrPDFSelectionFixture.document(texts: ["Protected source"])
            let data = try #require(original.dataRepresentation(options: [
                PDFDocumentWriteOption.userPasswordOption: "fixture-user", PDFDocumentWriteOption.ownerPasswordOption: "fixture-owner"
            ]))
            let document = try #require(PDFDocument(data: data))
            let view = views.makeView(document: document)
            let connection = ReadrPDFViewConnection()
            defer { connection.disconnect(view) }
            connection.connect(view)
            let generation = connection.generation
            #expect(connection.capabilities.isLocked)
            #expect(!connection.capabilities.canReadText)
            #expect(connection.pdfView == nil)
            #expect(document.unlock(withPassword: "fixture-user"))
            connection.connect(view)
            #expect(connection.capabilities.canReadText)
            #expect(connection.generation > generation)
            #expect(connection.pdfView === view)
            connection.disconnect(view)
            #expect(!connection.capabilities.isAvailable)
        }
    }
}
#endif

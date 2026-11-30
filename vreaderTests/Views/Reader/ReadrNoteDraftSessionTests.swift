#if canImport(UIKit)
import Foundation
import SwiftData
import Testing
@testable import vreader

@Suite("Readr new-note persistence retains retryable drafts") @MainActor
struct ReadrNoteDraftSessionTests {
    @Test(arguments: [BookFormat.txt, .md])
    func annotationFailureKeepsExactDraftAndRetriesBothWrites(format: BookFormat) async throws {
        let h = ReadrNoteHarness(format: format)
        let session = h.session()
        await h.annotations.setAddFailure(true)
        let failed = await session.save()
        #expect(!failed)
        #expect(session.draft == "  retained draft  ")
        #expect(session.errorMessage?.contains("retry") == true)
        #expect(!session.isSaving && !session.didSave)
        #expect(await h.highlights.addCount == 0)
        await h.annotations.setAddFailure(false)
        let saved = await session.save()
        #expect(saved && session.didSave)
        #expect(session.errorMessage == nil)
        let notes = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        let marks = try await h.highlights.fetchHighlights(forBookWithKey: h.key)
        #expect(notes.count == 1 && marks.count == 1)
        #expect(notes.first?.content == "retained draft")
        #expect(marks.first?.note == "retained draft")
        #expect(marks.first?.selectedText == "  exact quote  ")
    }

    @Test(arguments: [BookFormat.txt, .md])
    func actualSwiftDataPartialSaveRetriesTheSameAnnotationID(format: BookFormat) async throws {
        let container = try ModelContainer(for: Schema(SchemaV9.models),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let persistence = PersistenceActor(modelContainer: container)
        let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "d", count: 64),
                                              fileByteCount: 500, format: format)
        let key = fingerprint.canonicalKey
        _ = try await persistence.insertBook(BookRecord(fingerprintKey: key, title: "Note retry fixture",
            author: nil, coverImagePath: nil, fingerprint: fingerprint,
            provenance: CollectionTestHelper.makeProvenance(), detectedEncoding: nil, addedAt: Date()))
        let highlights = ReadrNoteHighlightProbe(base: persistence)
        let renderer = ReadrNoteRendererProbe()
        let coordinator = HighlightCoordinator(renderer: renderer, persistence: highlights, bookFingerprintKey: key)
        let session = ReadrNoteDraftSession(locator: Locator.validated(bookFingerprint: fingerprint,
            charRangeStartUTF16: 20, charRangeEndUTF16: 25)!, selectedText: "exact",
            readerToken: UUID(), annotationPersistence: persistence, highlightCoordinator: coordinator)
        session.draft = "First draft"
        await highlights.setAddFailure(true)
        let first = await session.save()
        #expect(!first)
        let partial = try await persistence.fetchAnnotations(forBookWithKey: key)
        let committed = try #require(partial.first)
        #expect(partial.count == 1)
        #expect(session.annotationID == committed.annotationId)
        #expect(session.errorMessage?.contains("saved") == true)

        session.draft = "  Revised after failure  "
        await highlights.setAddFailure(false)
        let second = await session.save()
        #expect(second)
        let notes = try await persistence.fetchAnnotations(forBookWithKey: key)
        let marks = try await persistence.fetchHighlights(forBookWithKey: key)
        #expect(notes.count == 1 && marks.count == 1)
        #expect(notes.first?.annotationId == committed.annotationId)
        #expect(notes.first?.content == "Revised after failure")
        #expect(marks.first?.note == "Revised after failure")
        #expect(session.draft == "  Revised after failure  ")
    }

    @Test func failedUpdateOfPartialAnnotationNeverProceedsToHighlight() async throws {
        let h = ReadrNoteHarness()
        let session = h.session(draft: "First")
        await h.highlights.setAddFailure(true)
        _ = await session.save()
        let original = try #require(session.annotationID)
        session.draft = "Second"
        await h.annotations.setUpdateFailure(true)
        await h.highlights.setAddFailure(false)
        let failed = await session.save()
        #expect(!failed && !session.didSave)
        #expect(await h.annotations.addCount == 1)
        #expect(await h.annotations.updateIDs == [original])
        #expect(await h.highlights.addCount == 1)
        #expect(session.draft == "Second")
        let beforeRetry = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        #expect(beforeRetry.first?.content == "First")
        await h.annotations.setUpdateFailure(false)
        let retried = await session.save()
        #expect(retried)
        #expect(await h.annotations.addCount == 1)
        #expect(await h.highlights.addCount == 2)
        let afterRetry = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        #expect(afterRetry.first?.annotationId == original)
        #expect(afterRetry.first?.content == "Second")
    }

    @Test func existingHighlightNoteFailureRetriesItsActualIDWithoutAnotherCreate() async throws {
        let h = ReadrNoteHarness()
        let session = h.session(draft: "Replacement note")
        let existing = try await h.highlights.addHighlight(locator: session.locator,
            selectedText: session.selectedText, color: "blue", note: "Old note", toBookWithKey: h.key)
        await h.highlights.setUpdateFailure(true)
        let failed = await session.save()
        #expect(!failed)
        #expect(session.highlightID == existing.highlightId)
        #expect(session.draft == "Replacement note")
        #expect(await h.highlights.addCount == 2) // seed + dedupe lookup
        await h.highlights.setUpdateFailure(false)
        let saved = await session.save()
        #expect(saved)
        #expect(await h.highlights.addCount == 2)
        #expect(await h.highlights.updateIDs == [existing.highlightId, existing.highlightId])
        let records = try await h.highlights.fetchHighlights(forBookWithKey: h.key)
        #expect(records.count == 1)
        #expect(records.first?.highlightId == existing.highlightId)
        #expect(records.first?.note == "Replacement note")
        #expect(records.first?.color == "blue")
    }

    @Test func readiumFailureKeepsExactNativeAnchorQuoteAndDraftUntilRetry() async throws {
        let h = ReadrNoteHarness(format: .epub)
        let inputs = try #require(ReadiumSelectionHighlightBuilder.makeInputs(
            highlight: "  שָׁלוֹם 🌍  ", before: "before ", after: " after", href: "OPS/chapter2.xhtml",
            progression: 0.37, fingerprint: h.fingerprint))
        let session = ReadrNoteDraftSession.readium(inputs: inputs, readerToken: h.readerToken,
                                                   highlightCoordinator: h.coordinator)
        session.draft = "  My Readium draft  "
        await h.highlights.setAddFailure(true)
        let failed = await session.save()
        #expect(!failed && !session.didSave)
        #expect(session.draft == "  My Readium draft  ")
        #expect(session.locator == inputs.locator && session.anchor == inputs.anchor)
        #expect(session.errorMessage?.contains("retry") == true)
        await h.highlights.setAddFailure(false)
        let saved = await session.save()
        #expect(saved)
        let records = try await h.highlights.fetchHighlights(forBookWithKey: h.key)
        #expect(records.count == 1)
        #expect(records.first?.anchor == inputs.anchor)
        #expect(records.first?.locator == inputs.locator)
        #expect(records.first?.selectedText == inputs.selectedText)
        #expect(records.first?.note == "My Readium draft")
        #expect(await h.annotations.addCount == 0)
    }

    @Test func nativeLocatorIsCapturedAtPresentationBeforeReaderSourceChanges() async throws {
        let h = ReadrNoteHarness()
        var chapterBase = 100
        let deps = ReaderNotificationDeps(bookFingerprintKey: h.key, bookFingerprint: h.fingerprint,
            readerToken: h.readerToken, bookmarkPersistence: NoOpBookmarkStore(),
            highlightPersistence: h.highlights, annotationPersistence: h.annotations,
            locatorFactory: { fp, start, end, _ in
                Locator.validated(bookFingerprint: fp, charRangeStartUTF16: chapterBase + start,
                                  charRangeEndUTF16: chapterBase + end)!
            }, sourceText: { "Captured source" },
            makeCurrentLocator: { .init(bookFingerprint: h.fingerprint) }, onNavigate: { _ in })
        let session = try #require(ReadrNoteDraftSession.nativeText(
            info: .init(selectedText: "Hello", startUTF16: 10, endUTF16: 15), deps: deps,
            highlightCoordinator: h.coordinator))
        chapterBase = 2_000
        session.draft = "Captured note"
        let saved = await session.save()
        #expect(saved)
        let records = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        #expect(records.first?.locator.charRangeStartUTF16 == 110)
        #expect(records.first?.locator.charRangeEndUTF16 == 115)
    }
}
#endif

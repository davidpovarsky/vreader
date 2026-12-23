#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr Foliate selection")
@MainActor
struct ReadrFoliateSelectionTests {
    private let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
        fileByteCount: 4096, format: .azw3)

    @Test func nativeCFIAndExactTextSurviveCreate() async throws {
        let session = ReadrFoliateSelectionSession()
        let text = "  שָׁלוֹם 🌍\nExact quote "
        let selection = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/8!/4/2)", "text": text
        ], bookKey: fingerprint.canonicalKey))
        let persistence = FoliateSelectionPersistence()
        let center = NotificationCenter()
        nonisolated(unsafe) var repaint: Notification?
        let observer = center.addObserver(forName: .foliateRequestAnnotationJSCreate,
            object: nil, queue: nil) { repaint = $0 }
        defer { center.removeObserver(observer) }

        let draft = "  Exact note  "
        try await session.save(selection, color: .blue, note: draft,
            persistence: persistence, on: center)

        let record = try #require(await persistence.saved)
        #expect(record.selectedText == text)
        #expect(record.locator.cfi == selection.cfi)
        #expect(record.locator.charOffsetUTF16 == nil)
        #expect(record.locator.charRangeStartUTF16 == nil)
        #expect(record.locator.charRangeEndUTF16 == nil)
        #expect(record.anchor == selection.anchor)
        #expect(record.color == "blue")
        // The shared note contract preserves nonblank drafts verbatim.
        #expect(record.note == draft)
        #expect(repaint?.userInfo?["cfi"] as? String == selection.cfi)
        #expect(repaint?.userInfo?["color"] as? String == "blue")
        #expect(repaint?.userInfo?["fingerprintKey"] as? String == fingerprint.canonicalKey)
    }

    @Test(arguments: [nil, "", "   ", "\n\n", "\t \n"])
    func blankOrMissingNotesPersistAsAbsent(draft: String?) async throws {
        let session = ReadrFoliateSelectionSession()
        let selection = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/4)", "text": "Exact quote"
        ], bookKey: fingerprint.canonicalKey))
        let persistence = FoliateSelectionPersistence()
        try await session.save(selection, color: .yellow, note: draft,
            persistence: persistence, on: NotificationCenter())
        let record = try #require(await persistence.saved)
        #expect(record.note == nil)
        #expect(record.selectedText == selection.text)
        #expect(record.anchor == selection.anchor)
    }

    /// The menu closes before its observers run. Dropping the passage there lost the highlight.
    @Test func colourAndNoteKeepTheirPassageAfterTheMenuCloses() throws {
        let session = ReadrFoliateSelectionSession()
        let selection = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/2)", "text": "Passage"
        ], bookKey: fingerprint.canonicalKey))
        for action in [SelectionPopoverAction.highlight(.blue), .note] {
            let token = session.store(selection)
            session.didDispatch(action, token: token)
            #expect(session.consume(token: token) == selection)
        }
        let token = session.store(selection)
        session.didDispatch(.copy, token: token)
        #expect(session.token == nil)
        #expect(session.consume(token: token) == nil)
    }

    @Test func staleAndReplayedTokensCannotCreateOrEditAnotherSelection() throws {
        let session = ReadrFoliateSelectionSession()
        let first = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/2)", "text": "First"
        ], bookKey: fingerprint.canonicalKey))
        let second = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/4)", "text": "Second"
        ], bookKey: fingerprint.canonicalKey))
        let oldToken = session.store(first)
        let currentToken = session.store(second)
        #expect(session.consume(token: oldToken) == nil)
        #expect(session.consume(token: nil) == nil)
        #expect(session.consume(token: currentToken) == second)
        #expect(session.consume(token: currentToken) == nil)
    }

    @Test func wrongBookAndEmptyNativeLocationAreRejected() {
        let info: [AnyHashable: Any] = ["fingerprintKey": fingerprint.canonicalKey,
            "cfi": "epubcfi(/6/4)", "text": "Exact"]
        #expect(ReadrFoliateSelection(userInfo: info, bookKey: "another-book") == nil)
        var invalid = info
        invalid["cfi"] = " \n"
        #expect(ReadrFoliateSelection(userInfo: invalid, bookKey: fingerprint.canonicalKey) == nil)
        invalid = info
        invalid["text"] = " \n"
        #expect(ReadrFoliateSelection(userInfo: invalid, bookKey: fingerprint.canonicalKey) == nil)
    }

    @Test func persistenceFailureNeverPaintsAnUnsavedHighlight() async throws {
        let session = ReadrFoliateSelectionSession()
        let selection = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": fingerprint.canonicalKey, "cfi": "epubcfi(/6/4)", "text": "Exact"
        ], bookKey: fingerprint.canonicalKey))
        let center = NotificationCenter()
        nonisolated(unsafe) var paints = 0
        let observer = center.addObserver(forName: .foliateRequestAnnotationJSCreate,
            object: nil, queue: nil) { _ in paints += 1 }
        defer { center.removeObserver(observer) }
        do {
            try await session.save(selection, color: .yellow, note: nil,
                persistence: FoliateSelectionPersistence(fails: true), on: center)
            Issue.record("Expected persistence failure")
        } catch {}
        #expect(paints == 0)
    }
}

private actor FoliateSelectionPersistence: HighlightPersisting {
    enum Failure: Error { case unavailable }
    private let fails: Bool
    private(set) var saved: HighlightRecord?
    init(fails: Bool = false) { self.fails = fails }
    func addHighlight(locator: Locator, selectedText: String, color: String, note: String?,
                      toBookWithKey key: String) async throws -> HighlightRecord {
        try await addHighlight(locator: locator, anchor: nil, selectedText: selectedText,
            color: color, note: note, toBookWithKey: key)
    }
    func addHighlight(locator: Locator, anchor: AnnotationAnchor?, selectedText: String,
                      color: String, note: String?, toBookWithKey key: String) async throws -> HighlightRecord {
        if fails { throw Failure.unavailable }
        let record = HighlightRecord(highlightId: UUID(), locator: locator, anchor: anchor,
            profileKey: key, selectedText: selectedText, color: color, note: note,
            createdAt: .distantPast, updatedAt: .distantPast)
        saved = record
        return record
    }
    func removeHighlight(highlightId: UUID) async throws {}
    func updateHighlightNote(highlightId: UUID, note: String?) async throws {}
    func updateHighlightColor(highlightId: UUID, color: String) async throws {}
    func fetchHighlights(forBookWithKey key: String) async throws -> [HighlightRecord] { [] }
}
#endif

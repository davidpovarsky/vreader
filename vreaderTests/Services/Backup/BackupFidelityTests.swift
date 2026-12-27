import Foundation
import Testing
import SwiftData
@testable import vreader

@Suite("Backup selection and position fidelity")
struct BackupFidelityTests {
    private let directory = FileManager.default.temporaryDirectory

    private func library(_ fp: DocumentFingerprint) async throws -> PersistenceActor {
        let store = try CollectionTestHelper.makePersistence()
        _ = try await store.insertBook(BookRecord(
            fingerprintKey: fp.canonicalKey, title: "Fixture", author: nil, coverImagePath: nil,
            fingerprint: fp, provenance: CollectionTestHelper.makeProvenance(), detectedEncoding: nil,
            addedAt: Date(timeIntervalSince1970: 1_600_000_000)
        ))
        return store
    }

    private func selection(_ format: BookFormat, _ offset: Int) -> AnnotationAnchor {
        if format == .pdf {
            return .pdf(page: 4, rects: [
                CGRect(x: 0.1, y: CGFloat(offset) / 10, width: 0.3, height: 0.04)
            ])
        }
        return .epub(href: "ch.xhtml", cfi: "", serializedRange: EPUBSerializedRange(
            startContainerPath: "/p/text()", startOffset: offset,
            endContainerPath: "/p/text()", endOffset: offset + 1
        ))
    }

    @Test(arguments: [BookFormat.pdf, .epub])
    func distinctSelectionsAtOneLocator(_ format: BookFormat) async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: format)
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(
            bookFingerprint: fp, href: format == .epub ? "ch.xhtml" : nil, page: format == .pdf ? 4 : nil
        ))
        let source = try await library(fp)
        let target = try await library(fp)
        let first = try await source.addHighlight(
            locator: locator, anchor: selection(format, 1), selectedText: "א", color: "yellow",
            note: nil, toBookWithKey: key
        )
        let second = try await source.addHighlight(
            locator: locator, anchor: selection(format, 2), selectedText: "文", color: "blue",
            note: "second", toBookWithKey: key
        )
        try await source.updateHighlightNote(highlightId: first.highlightId, note: "edited")
        try await source.updateHighlightColor(highlightId: first.highlightId, color: "green")
        // Only the exact local selection should adopt the backed-up identity.
        _ = try await target.addHighlight(
            locator: locator, anchor: first.anchor, selectedText: "א", color: "red",
            note: nil, toBookWithKey: key
        )
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        for _ in 0..<2 {
            try await restorer.restoreAnnotations(from: data)
            let rows = try await target.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 2)
            let a = rows.first { $0.highlightId == first.highlightId }
            let b = rows.first { $0.highlightId == second.highlightId }
            #expect(a?.anchor == first.anchor)
            #expect(a?.note == "edited")
            #expect(a?.color == "green")
            #expect(b?.anchor == second.anchor)
            #expect(b?.note == "second")
            #expect(b?.selectedText == "文")
        }
    }

    @Test func legacyAndAnchoredSelectionsRemainDistinct() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml"))
        let source = try await library(fp)
        let target = try await library(fp)
        let legacy = try await source.addHighlight(
            locator: locator, selectedText: "a", color: "blue", note: nil, toBookWithKey: key
        )
        let local = try await target.addHighlight(
            locator: locator, anchor: selection(.epub, 1), selectedText: "b", color: "green",
            note: "local", toBookWithKey: key
        )
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        for _ in 0..<2 {
            try await restorer.restoreAnnotations(from: data)
            let rows = try await target.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 2)
            #expect(rows.contains(local))
            #expect(rows.contains { $0.highlightId == legacy.highlightId && $0.anchor == nil })
        }
    }

    private func position(_ fp: DocumentFingerprint, _ locator: Locator) -> VReaderLocator {
        VReaderLocator(
            fingerprintKey: fp.canonicalKey, originalFormat: fp.format, engine: .readium,
            readiumLocatorJSON: #"{"href":"ch.xhtml","type":"application/xhtml+xml","locations":{"progression":0.5,"position":9}}"#,
            legacyLocator: locator
        )
    }

    @Test func readiumPositionRoundTripsBothLocators() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml", progression: 0.5))
        let envelope = position(fp, locator)
        let source = try await library(fp)
        try await source.saveVReaderLocator(
            bookFingerprintKey: key, vreaderLocator: envelope, legacyLocator: locator, deviceId: "source"
        )
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectPositions()
        let container = try CollectionTestHelper.makeContainer()
        let target = PersistenceActor(modelContainer: container)
        _ = try await CollectionTestHelper.insertBook(persistence: target)
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        var restoredAt: Date?
        for _ in 0..<2 {
            try await restorer.restorePositions(from: data)
            let rows = try ModelContext(container).fetch(FetchDescriptor<ReadingPosition>())
            #expect(rows.count == 1)
            if let restoredAt { #expect(rows.first?.updatedAt == restoredAt) }
            restoredAt = rows.first?.updatedAt
            #expect(try await target.loadPosition(bookFingerprintKey: key) == locator)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == envelope)
        }
    }

    // Change one field in the emitted JSON so these cases exercise section decoding too.
    private func changing(
        _ data: Data, section: String, field: String, value: Any?, version: Int = 3
    ) throws -> Data {
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var rows = try #require(json[section] as? [[String: Any]])
        try #require(rows.count == 1)
        rows[0][field] = value
        json[section] = rows
        json["schemaVersion"] = version
        return try JSONSerialization.data(withJSONObject: json)
    }

    @Test func missingOrDamagedAnchorKeepsLocalSelectionAndRestoresOnFreshDevice() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml"))
        let source = try await library(fp)
        let original = try await source.addHighlight(
            locator: locator, anchor: selection(.epub, 2), selectedText: "字", color: "green",
            note: "saved", toBookWithKey: key
        )
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        for value: Any? in [nil, NSNull(), 42, ["unknown": [:]]] {
            let archive = try changing(data, section: "highlights", field: "anchor", value: value,
                                       version: value == nil ? 1 : 3)
            try await source.updateHighlightNote(highlightId: original.highlightId, note: nil)
            let local = BackupDataRestorer(persistence: source, perBookSettingsBaseURL: directory)
            try await local.restoreAnnotations(from: archive)
            let rows = try await source.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 1)
            #expect(rows.first?.anchor == original.anchor)
            #expect(rows.first?.note == original.note)

            let target = try await library(fp)
            let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
            try await restorer.restoreAnnotations(from: archive)
            let fresh = try await target.fetchHighlights(forBookWithKey: key)
            #expect(fresh.count == 1)
            #expect(fresh.first?.locator == locator)
            #expect(fresh.first?.anchor == nil)
            // The full archive repairs the same UUID in place.
            try await restorer.restoreAnnotations(from: data)
            let repaired = try await target.fetchHighlights(forBookWithKey: key)
            #expect(repaired.count == 1)
            #expect(repaired.first?.anchor == original.anchor)
        }
    }

    @Test func legacyOrUnreadablePositionReplacesLocalPositionAsBefore() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml", progression: 0.5))
        let fallback = try #require(Locator.validated(bookFingerprint: fp, href: "old.xhtml"))
        let source = try await library(fp)
        try await source.savePosition(bookFingerprintKey: key, locator: fallback, deviceId: "source")
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectPositions()
        let target = try await library(fp)
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        let envelope = position(fp, locator)
        var foreign = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(envelope)) as? [String: Any])
        foreign["fingerprintKey"] = "other"
        var corrupt = foreign
        corrupt["fingerprintKey"] = key
        corrupt["readiumLocatorJSON"] = "{"
        for value: Any? in [nil, NSNull(), "broken", foreign, corrupt] {
            try await target.saveVReaderLocator(
                bookFingerprintKey: key, vreaderLocator: envelope, legacyLocator: locator, deviceId: "local"
            )
            let archive = try changing(data, section: "positions", field: "vreaderLocator", value: value,
                                       version: value == nil ? 2 : 3)
            try await restorer.restorePositions(from: archive)
            #expect(try await target.loadPosition(bookFingerprintKey: key) == fallback)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == nil)
        }
    }
}

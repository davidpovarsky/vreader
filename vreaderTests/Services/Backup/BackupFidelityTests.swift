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

extension BackupFidelityTests {
    @Test(arguments: [true, false])
    func oneMissingAnchorUsesUniqueSelection(archiveHasAnchor: Bool) async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let source = try await library(fp), target = try await library(fp)
        let good = selection(.pdf, 1)
        let original = try await source.addHighlight(
            locator: locator, anchor: archiveHasAnchor ? good : nil, selectedText: "same",
            color: "green", note: "archive", toBookWithKey: key)
        _ = try await target.addHighlight(
            locator: locator, anchor: archiveHasAnchor ? nil : good, selectedText: "same",
            color: "blue", note: nil, toBookWithKey: key)
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        for _ in 0..<2 {
            try await restorer.restoreAnnotations(from: data)
            let rows = try await target.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 1)
            #expect(rows.first?.highlightId == original.highlightId)
            #expect(rows.first?.anchor == good)
            #expect(rows.first?.note == "archive")
        }
    }

    @Test func ambiguousLegacySelectionKeepsBothLocalRanges() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let source = try await library(fp), target = try await library(fp)
        _ = try await source.addHighlight(locator: locator, selectedText: "same", color: "yellow",
                                          note: nil, toBookWithKey: key)
        for i in 1...2 {
            _ = try await target.addHighlight(locator: locator, anchor: selection(.pdf, i),
                selectedText: "same", color: "blue", note: "local", toBookWithKey: key)
        }
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        for _ in 0..<2 {
            try await restorer.restoreAnnotations(from: data)
            let rows = try await target.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 3)
            #expect(rows.filter { $0.note == "local" && $0.anchor != nil }.count == 2)
        }
    }

    @Test func legacyFallbackDoesNotTakeAnExactMatchLaterInTheArchive() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let target = try await library(fp)
        let anchor = selection(.pdf, 1)
        _ = try await target.addHighlight(locator: locator, anchor: anchor, selectedText: "same",
                                          color: "blue", note: nil, toBookWithKey: key)
        let json = String(decoding: try JSONEncoder().encode(locator), as: UTF8.self)
        let entries = [nil, anchor].map { value in
            BackupHighlight(highlightId: UUID(), bookFingerprintKey: key, locatorJSON: json,
                            selectedText: "same", color: "green", note: nil, createdAt: Date(),
                            updatedAt: Date(), anchor: value)
        }
        let archive = BackupAnnotationsEnvelope(schemaVersion: 3, highlights: entries, bookmarks: [], notes: [])
        for _ in 0..<2 {
            try await target.restoreBackupAnnotations(archive)
            let rows = try await target.fetchHighlights(forBookWithKey: key)
            #expect(rows.count == 2)
            for entry in entries {
                #expect(rows.contains { $0.highlightId == entry.highlightId && $0.anchor == entry.anchor })
            }
        }
    }

    @Test func invalidPDFAnchorCannotReplaceASelection() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let key = fp.canonicalKey
        let locator = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let local = try await library(fp)
        let original = try await local.addHighlight(locator: locator, anchor: selection(.pdf, 1),
            selectedText: "same", color: "blue", note: nil, toBookWithKey: key)
        let data = try await BackupDataCollector(persistence: local, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let rect = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        let invalid: [AnnotationAnchor] = [
            .pdf(page: -1, rects: [rect]), .pdf(page: 4, rects: []), .pdf(page: 5, rects: [rect]),
            .pdf(page: 4, rects: [.zero]), .pdf(page: 4, rects: [rect.offsetBy(dx: 0.8, dy: 0)]),
            .pdf(page: 4, rects: [CGRect(x: 0.5, y: 0.1, width: -0.1, height: 0.1)])
        ]
        for anchor in invalid {
            let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(anchor))
            let archive = try changing(data, section: "highlights", field: "anchor", value: value)
            let fresh = try await library(fp)
            for target in [local, fresh] {
                try await BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
                    .restoreAnnotations(from: archive)
                let rows = try await target.fetchHighlights(forBookWithKey: key)
                #expect(rows.count == 1)
                #expect(rows.first?.locator == locator)
                #expect(rows.first?.anchor == (target === local ? original.anchor : nil))
            }
        }
    }

    @Test func contradictoryEnvelopeCannotOverridePlainPosition() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let key = fp.canonicalKey
        let plain = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml", progression: 0.5))
        let other = try #require(Locator.validated(bookFingerprint: fp, href: "other.xhtml", progression: 0.1))
        let target = try await library(fp)
        try await target.savePosition(bookFingerprintKey: key, locator: plain, deviceId: "source")
        let data = try await BackupDataCollector(persistence: target, perBookSettingsBaseURL: directory)
            .collectPositions()
        let stale = #"{"href":"other.xhtml","type":"application/xhtml+xml","locations":{"progression":0.1}}"#
        let moved = #"{"href":"ch.xhtml","type":"application/xhtml+xml","locations":{"progression":0.7}}"#
        for (legacy, json) in [(other, stale), (plain, stale), (nil, stale), (plain, moved),
                               (other, position(fp, plain).readiumLocatorJSON)] as [(Locator?, String?)] {
            let envelope = VReaderLocator(fingerprintKey: key, originalFormat: .epub, engine: .readium,
                                          readiumLocatorJSON: json, legacyLocator: legacy)
            let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(envelope))
            let archive = try changing(data, section: "positions", field: "vreaderLocator", value: value)
            try await target.saveVReaderLocator(bookFingerprintKey: key, vreaderLocator: position(fp, other),
                                               legacyLocator: other, deviceId: "local")
            try await BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
                .restorePositions(from: archive)
            #expect(try await target.loadPosition(bookFingerprintKey: key) == plain)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == nil)
        }
    }
}

extension BackupFidelityTests {
    private func addCopy(_ store: PersistenceActor, _ locator: Locator,
                         _ anchor: AnnotationAnchor?) async throws -> HighlightRecord {
        try await store.addHighlight(locator: locator, anchor: anchor, selectedText: "same",
            color: "blue", note: nil, toBookWithKey: locator.bookFingerprint.canonicalKey)
    }

    @Test func legacyRoundTripKeepsEachDevicesOwnRectangle() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let loc = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let a = try await library(fp), b = try await library(fp)
        let original = try await addCopy(a, loc, selection(.pdf, 1))
        let other = try await addCopy(b, loc, selection(.pdf, 2))
        let data = try await BackupDataCollector(persistence: a, perBookSettingsBaseURL: directory).collectAnnotations()
        let old = try changing(data, section: "highlights", field: "anchor", value: nil)
        try await BackupDataRestorer(persistence: b, perBookSettingsBaseURL: directory).restoreAnnotations(from: old)
        let adopted = try await b.fetchHighlights(forBookWithKey: fp.canonicalKey)
        #expect(adopted.count == 1)
        #expect(adopted.first?.highlightId == original.highlightId)
        #expect(adopted.first?.anchor == other.anchor)
        let back = try await BackupDataCollector(persistence: b, perBookSettingsBaseURL: directory).collectAnnotations()
        for _ in 0..<2 {
            try await BackupDataRestorer(persistence: a, perBookSettingsBaseURL: directory).restoreAnnotations(from: back)
            let rows = try await a.fetchHighlights(forBookWithKey: fp.canonicalKey)
            #expect(rows.count == 1)
            #expect(rows.first?.anchor == original.anchor)
        }
    }

    @Test func legacyCopyPrefersTheOnlyUnanchoredRow() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let loc = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let source = try await library(fp), target = try await library(fp)
        let incoming = try await addCopy(source, loc, nil)
        _ = try await addCopy(target, loc, nil)
        let precise = try await addCopy(target, loc, selection(.pdf, 1))
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        for _ in 0..<2 {
            try await BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
                .restoreAnnotations(from: data)
            let rows = try await target.fetchHighlights(forBookWithKey: fp.canonicalKey)
            #expect(rows.count == 2)
            #expect(rows.contains(precise))
            #expect(rows.contains { $0.highlightId == incoming.highlightId && $0.anchor == nil })
        }
    }

    @Test func conflictingFoliateCFICannotReplaceThePlainLocation() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .azw3)
        let cfi = "epubcfi(/6/2!/4/2/1:0)"
        let loc = try #require(Locator.validated(bookFingerprint: fp, cfi: cfi))
        let empty = EPUBSerializedRange(startContainerPath: "", startOffset: 0, endContainerPath: "", endOffset: 0)
        let local = try await library(fp), fresh = try await library(fp)
        let original = try await addCopy(local, loc, .epub(href: "", cfi: cfi, serializedRange: empty))
        let data = try await BackupDataCollector(persistence: local, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        let bad = AnnotationAnchor.epub(href: "", cfi: "epubcfi(/6/2!/4/2/1:99)", serializedRange: empty)
        let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(bad))
        let archive = try changing(data, section: "highlights", field: "anchor", value: value)
        for store in [local, fresh] {
            try await BackupDataRestorer(persistence: store, perBookSettingsBaseURL: directory)
                .restoreAnnotations(from: archive)
            let rows = try await store.fetchHighlights(forBookWithKey: fp.canonicalKey)
            #expect(rows.count == 1)
            #expect(rows.first?.locator == loc)
            #expect(rows.first?.anchor == (store === local ? original.anchor : nil))
        }
    }

    @Test func usablePDFRectanglesSurviveClippingAndRounding() async throws {
        let fp = CollectionTestHelper.makeFingerprint(format: .pdf)
        let loc = try #require(Locator.validated(bookFingerprint: fp, page: 4))
        let source = try await library(fp), target = try await library(fp)
        let good = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.1)
        let clipped = CGRect(x: 1, y: 0.2, width: 0, height: 0.1)
        let edge = CGRect(x: 0.5, y: 0.3, width: 0.5000000000000002, height: 0.2)
        _ = try await addCopy(source, loc, .pdf(page: 4, rects: [good, clipped, edge]))
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectAnnotations()
        try await BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
            .restoreAnnotations(from: data)
        let rows = try await target.fetchHighlights(forBookWithKey: fp.canonicalKey)
        let bounded = CGRect(x: 0.5, y: 0.3, width: 0.5, height: 0.2)
        #expect(rows.first?.anchor == .pdf(page: 4, rects: [good, bounded]))
    }

    @Test func readiumProgressionsAllowJSONRounding() async throws {
        let fp = CollectionTestHelper.makeFingerprint()
        let p = 1.0 / 1379.0
        let loc = try #require(Locator.validated(bookFingerprint: fp, href: "ch.xhtml",
                                                progression: p, totalProgression: 0.5))
        let json = """
        {"href":"ch.xhtml","type":"application/xhtml+xml",
         "locations":{"progression":\(p.nextUp),"totalProgression":\(0.5.nextDown)}}
        """
        let envelope = VReaderLocator(fingerprintKey: fp.canonicalKey, originalFormat: .epub,
                                      engine: .readium, readiumLocatorJSON: json, legacyLocator: loc)
        let target = try await library(fp)
        let entry = BackupPosition(bookFingerprintKey: fp.canonicalKey,
            locatorJSON: String(decoding: try JSONEncoder().encode(loc), as: UTF8.self),
            updatedAt: Date(), lastOpenedAt: nil, vreaderLocator: envelope)
        try await target.restoreBackupPositions([entry])
        #expect(try await target.loadVReaderLocator(bookFingerprintKey: fp.canonicalKey) == envelope)
    }
}

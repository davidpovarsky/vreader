import Foundation
import Testing
import SwiftData
@testable import vreader

@Suite("Backup position fidelity")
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
        let opened = Date(timeIntervalSince1970: 1_700_000_000)
        try await source.updateLastOpened(bookFingerprintKey: key, date: opened)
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
            #expect(try await target.fetchAllLibraryBooks().first?.lastOpenedAt == opened)
            if let restoredAt { #expect(rows.first?.updatedAt == restoredAt) }
            restoredAt = rows.first?.updatedAt
            #expect(try await target.loadPosition(bookFingerprintKey: key) == locator)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == envelope)
        }
    }

    // Change one field in the emitted JSON so these cases exercise section decoding too.
    private func changingEnvelope(_ data: Data, to value: Any?, version: Int = 3) throws -> Data {
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var rows = try #require(json["positions"] as? [[String: Any]])
        try #require(rows.count == 1)
        rows[0]["vreaderLocator"] = value
        json["positions"] = rows
        json["schemaVersion"] = version
        return try JSONSerialization.data(withJSONObject: json)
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
        let valid = VReaderLocator(fingerprintKey: key, originalFormat: .epub, engine: .readium,
                                   readiumLocatorJSON: #"{"href":"old.xhtml","type":"application/xhtml+xml"}"#,
                                   legacyLocator: fallback)
        var foreign = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(valid)) as? [String: Any])
        try await restorer.restorePositions(from: changingEnvelope(data, to: foreign))
        #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == valid)
        foreign["fingerprintKey"] = "other"
        var corrupt = foreign
        corrupt["fingerprintKey"] = key
        corrupt["readiumLocatorJSON"] = "{"
        for value: Any? in [nil, NSNull(), "broken", foreign, corrupt] {
            try await target.saveVReaderLocator(
                bookFingerprintKey: key, vreaderLocator: envelope, legacyLocator: locator, deviceId: "local"
            )
            let archive = try changingEnvelope(data, to: value, version: value == nil ? 2 : 3)
            try await restorer.restorePositions(from: archive)
            #expect(try await target.loadPosition(bookFingerprintKey: key) == fallback)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == nil)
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
        let restorer = BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
        let valid = position(fp, plain)
        let matching = try JSONSerialization.jsonObject(with: JSONEncoder().encode(valid))
        try await restorer.restorePositions(from: changingEnvelope(data, to: matching))
        #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == valid)
        let stale = #"{"href":"other.xhtml","type":"application/xhtml+xml","locations":{"progression":0.1}}"#
        let moved = #"{"href":"ch.xhtml","type":"application/xhtml+xml","locations":{"progression":0.7}}"#
        for (legacy, json) in [(other, stale), (plain, stale), (nil, stale), (plain, moved),
                               (other, position(fp, plain).readiumLocatorJSON)] as [(Locator?, String?)] {
            let envelope = VReaderLocator(fingerprintKey: key, originalFormat: .epub, engine: .readium,
                                          readiumLocatorJSON: json, legacyLocator: legacy)
            let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(envelope))
            let archive = try changingEnvelope(data, to: value)
            try await target.saveVReaderLocator(bookFingerprintKey: key, vreaderLocator: position(fp, other),
                                               legacyLocator: other, deviceId: "local")
            try await restorer.restorePositions(from: archive)
            #expect(try await target.loadPosition(bookFingerprintKey: key) == plain)
            #expect(try await target.loadVReaderLocator(bookFingerprintKey: key) == nil)
        }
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
        let source = try await library(fp)
        try await source.saveVReaderLocator(bookFingerprintKey: fp.canonicalKey, vreaderLocator: envelope,
                                           legacyLocator: loc, deviceId: "source")
        let data = try await BackupDataCollector(persistence: source, perBookSettingsBaseURL: directory)
            .collectPositions()
        try await BackupDataRestorer(persistence: target, perBookSettingsBaseURL: directory)
            .restorePositions(from: data)
        #expect(try await target.loadVReaderLocator(bookFingerprintKey: fp.canonicalKey) == envelope)
    }
}

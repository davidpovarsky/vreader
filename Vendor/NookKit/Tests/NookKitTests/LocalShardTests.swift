import Foundation
import XCTest
@testable import NookKit

final class LocalShardTests: XCTestCase {
    private func withLocalState(_ test: (ReaderStorage, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storage = ReaderStorage(appLocalDirectory: directory)
        try FileManager.default.createDirectory(at: storage.stateDirectoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try test(storage, storage.stateDirectoryURL.appendingPathComponent("fixture.json"))
    }

    func testLocalSnapshotDoesNotWaitForAnOutstandingCoordinatorClaim() throws {
        try withLocalState { storage, url in
            XCTAssertTrue(storage.readsLocalStateSnapshots)
            XCTAssertFalse(ReaderStorage(directoryURL: storage.directoryURL).readsLocalStateSnapshots)
            let original = try storage.restoreOrSeedState(deviceID: "fixture")
            let claimed = DispatchSemaphore(value: 0)
            let release = DispatchSemaphore(value: 0)
            let finished = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                var error: NSError?
                NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { _ in
                    claimed.signal()
                    _ = release.wait(timeout: .now() + 10)
                }
                finished.signal()
            }
            defer {
                release.signal()
                XCTAssertEqual(finished.wait(timeout: .now() + 10), .success)
            }
            XCTAssertEqual(claimed.wait(timeout: .now() + 10), .success)
            let before = ContinuousClock.now
            XCTAssertEqual(try storage.restoreOrSeedState(deviceID: "fixture").generation, original.generation)
            XCTAssertEqual(try storage.loadShards().map(\.deviceID), ["fixture"])
            XCTAssertLessThan(before.duration(to: .now), .seconds(5))
        }
    }

    func testCorruptOrWrongDeviceStateIsNeverReseeded() throws {
        try withLocalState { storage, url in
            for bytes in [Data("{".utf8), Data(#"{"deviceID":"other"}"#.utf8)] {
                try bytes.write(to: url, options: .atomic)
                XCTAssertThrowsError(try storage.restoreOrSeedState(deviceID: "fixture"))
                XCTAssertThrowsError(try storage.saveShard(DeviceStateDocument(deviceID: "fixture")))
                XCTAssertEqual(try Data(contentsOf: url), bytes)
            }
        }
    }

    func testStaleWriterCannotOverwriteNewerAtomicState() throws {
        try withLocalState { storage, url in
            let original = try storage.restoreOrSeedState(deviceID: "fixture")
            var newer = original
            newer.generation += 1
            try storage.saveShard(newer)
            let saved = try Data(contentsOf: url)
            XCTAssertThrowsError(try storage.saveShard(original))
            XCTAssertEqual(try Data(contentsOf: url), saved)
            XCTAssertEqual(try storage.restoreOrSeedState(deviceID: "fixture").generation, newer.generation)
        }
    }

    func testLegacyExtractionChoiceAndExplicitOverride() throws {
        let suite = UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        XCTAssertEqual(ArticleExtraction.selected(in: preferences), .automatic)
        preferences.set("readability", forKey: ReaderParserEngine.storageKey)
        XCTAssertEqual(ArticleExtraction.selected(in: preferences), .readability)
        preferences.set(false, forKey: "readerContentByDefault")
        XCTAssertEqual(ArticleExtraction.selected(in: preferences), .feedContent)
        preferences.set("sourceRules", forKey: ArticleExtraction.storageKey)
        XCTAssertEqual(ArticleExtraction.selected(in: preferences), .sourceRules)
        XCTAssertEqual(preferences.string(forKey: ReaderParserEngine.storageKey), "readability")
    }
}

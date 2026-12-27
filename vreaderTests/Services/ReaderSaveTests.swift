import Foundation
import Testing
@testable import NookKit

@Suite("Article save recovery")
@MainActor
struct ReaderSaveTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var article: Article {
        Article(id: "saved#1", feedID: "saved", title: "1", summary: "", bodyParagraphs: [],
                publishedAt: .now, url: URL(string: "https://example.org/1")!,
                estimatedReadMinutes: 1, isRead: false, isStarred: false)
    }

    @Test func failedReadWriteSurvivesFlushAndReopen() async throws {
        let storage = ReaderStorage(appLocalDirectory: root)
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let blocker = root.appendingPathComponent(".nook")
        try Data().write(to: blocker)
        let store = ReaderStore._makeForTesting(storage: storage)
        store.articles = [article]
        store.setRead(articleID: article.id, isRead: true)
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        #expect(storage.loadOwnShard(deviceID: "test") == nil)

        try files.removeItem(at: blocker)
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        let reopened = try ReaderStorage(appLocalDirectory: root).restoreOrSeedState(deviceID: "test")
        #expect(reopened.articleState[article.id]?.isRead?.value == true)
    }

    @Test func failedLocalLibraryRecordRetriesWithoutAnotherEdit() async throws {
        let storage = ReaderStorage(appLocalDirectory: root)
        let files = FileManager.default
        let database = root.appendingPathComponent("database")
        let offline = root.appendingPathComponent("offline")
        let replica = try ReplicaStore(syncDirectory: root, deviceID: "test", databaseDirectory: database)
        defer { try? files.removeItem(at: root) }
        let store = ReaderStore._makeForTesting(storage: storage, replicaStore: replica)
        store.articles = [article]
        try files.moveItem(at: database, to: offline)
        store.createFolder("folder")
        await store._waitForSavesForTesting()
        #expect(storage.loadOwnContentShard(deviceID: "test") == nil)

        try files.moveItem(at: offline, to: database)
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        let reopened = try ReplicaStore(syncDirectory: root, deviceID: "test", databaseDirectory: database)
        let snapshot = try reopened.reconcile(storage: storage)
        #expect(snapshot.library.articles.map(\.id) == [article.id])
    }

    @Test(arguments: [false, true])
    func retryAfterPeerUpdateKeepsNewerTitleOnBothDevices(importAlreadyFinished: Bool) async throws {
        let files = FileManager.default
        let storage = ReaderStorage(directoryURL: root)
        let database = root.appendingPathComponent("database")
        let offline = root.appendingPathComponent("offline")
        let local = try ReplicaStore(syncDirectory: root, deviceID: "test", databaseDirectory: database)
        defer { try? files.removeItem(at: root) }
        let store = ReaderStore._makeForTesting(storage: storage, replicaStore: local)
        let feed = Feed(id: article.feedID, title: "Feed", siteDescription: "", category: "",
                        systemImage: "", feedURL: article.url, siteURL: article.url, healthScore: 1)
        var library = ReaderLibrary(feeds: [feed], articles: [article], lastRefreshedAt: nil, folders: [])
        _ = try local.recordLocal(library, retainBodies: [])
        try local.publishIfNeeded(to: storage)
        store.feeds = library.feeds
        store.articles = library.articles

        try files.moveItem(at: database, to: offline)
        store.createFolder("Folder")
        await store._waitForSavesForTesting()
        try files.moveItem(at: offline, to: database)

        let peer = try ReplicaStore(syncDirectory: root, deviceID: "other",
                                    databaseDirectory: root.appendingPathComponent("peer"))
        _ = try peer.reconcile(storage: storage)
        library.feeds[0].title = "Peer feed"
        library.articles[0].title = "updated"
        _ = try peer.recordLocal(library, retainBodies: [])
        try peer.publishIfNeeded(to: storage)

        // A rescan already in flight may commit before its main-actor apply.
        if importAlreadyFinished {
            let imported = try local.reconcile(storage: storage)
            #expect(imported.library.articles.first?.title == "updated")
        }
        // Rescan twice without fetching a feed, then exercise the exit flush.
        await store.refreshFeedsAndWait(ids: [])
        await store.refreshFeedsAndWait(ids: [])
        #expect(store.articles.first?.title == "updated")
        #expect(store.feeds.first?.title == "Peer feed")
        #expect(try local.reconcile(storage: storage).library.articles.first?.title == "updated")
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        #expect(try peer.reconcile(storage: storage).library.articles.first?.title == "updated")

        store.articles[0].title = "later local edit"
        store.createFolder("Later")
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        #expect(try peer.reconcile(storage: storage).library.articles.first?.title == "later local edit")
    }

    @Test func recordingTheSameArticleTwiceKeepsItsRevision() throws {
        let replica = try ReplicaStore(syncDirectory: root, deviceID: "test", databaseDirectory: root)
        defer { try? FileManager.default.removeItem(at: root) }
        var item = article
        item.publishedAt = Date(timeIntervalSince1970: 1_700_000_000.25)
        var library = ReaderLibrary(feeds: [], articles: [item], lastRefreshedAt: nil, folders: [])
        let original = try replica.recordLocal(library, retainBodies: [])
        let duplicate = try replica.recordLocal(library, retainBodies: [])
        #expect(duplicate.revision == original.revision)
        library.articles[0].publishedAt.addTimeInterval(1)
        let changed = try replica.recordLocal(library, retainBodies: [])
        #expect(changed.revision > duplicate.revision)
    }

    @Test func pendingSaveDrainsWhenTheFirstReplicaIsReady() async throws {
        let storage = ReaderStorage(appLocalDirectory: root)
        let database = root.appendingPathComponent("database")
        defer { try? FileManager.default.removeItem(at: root) }
        var prior = try storage.restoreOrSeedState(deviceID: "test")
        prior.generation = 9
        prior.setArticleRead("earlier", true, hlc: .next(after: .zero, node: "test"))
        try storage.saveShard(prior)
        let store = ReaderStore._makeForTesting(storage: storage)
        store.articles = [article]
        store.createFolder("Before startup")
        try await store.bringSyncFolderOnline(storage: storage, replicaDirectory: database)
        defer { store.setSyncObservationActive(false) }
        await store._waitForSavesForTesting()
        #expect(storage.loadOwnContentShard(deviceID: "test")?.articles[article.id] != nil)
        #expect(store.articles.map(\.id) == [article.id])
        #expect(store.folders.contains("Before startup"))
        let saved = try #require(storage.loadOwnShard(deviceID: "test"))
        #expect(saved.articleState["earlier"]?.isRead?.value == true)
        #expect(saved.folders["Before startup"]?.value == true)
        #expect(saved.generation > prior.generation)
    }

    @Test func switchingFoldersRetiresTheOldRetryAndPublishesOnlyToTheNewReplica() async throws {
        let files = FileManager.default
        let old = ReaderStorage(directoryURL: root.appendingPathComponent("old"))
        let new = ReaderStorage(directoryURL: root.appendingPathComponent("new"))
        let database = root.appendingPathComponent("database")
        let offline = root.appendingPathComponent("offline")
        let replica = try ReplicaStore(syncDirectory: old.directoryURL, deviceID: "test", databaseDirectory: database)
        defer { try? files.removeItem(at: root) }
        let store = ReaderStore._makeForTesting(storage: old, replicaStore: replica)
        store.articles = [article]
        try files.moveItem(at: database, to: offline)
        store.createFolder("Old")
        await store._waitForSavesForTesting()

        try await store.bringSyncFolderOnline(storage: new, replicaDirectory: root.appendingPathComponent("newDatabase"))
        try files.moveItem(at: offline, to: database)
        defer { store.setSyncObservationActive(false) }
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        #expect(old.loadOwnContentShard(deviceID: "test") == nil)
        // Reconciliation publishes an empty initial shard to the new folder.
        #expect(new.loadOwnContentShard(deviceID: "test")?.articles == [:])
        #expect(!store.folders.contains("Old"))

        var next = article
        next.id = "new"
        store.articles = [next]
        store.createFolder("New")
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        let content = try #require(new.loadOwnContentShard(deviceID: "test"))
        #expect(Set(content.articles.keys) == ["new"])
        #expect(new.loadOwnShard(deviceID: "test")?.folders["Old"] == nil)
        #expect(old.loadOwnContentShard(deviceID: "test") == nil)
    }

    @Test func immediateFlushPersistsLatestToggleAndRejectsStaleWrite() async throws {
        let storage = ReaderStorage(appLocalDirectory: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ReaderStore._makeForTesting(storage: storage)
        store.articles = [article]
        store.setRead(articleID: article.id, isRead: true)
        let older = store._shardForTesting
        store.setRead(articleID: article.id, isRead: false)
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()

        #expect(throws: CocoaError.self) { try storage.saveShard(older) }
        let reopened = try ReaderStorage(appLocalDirectory: root).restoreOrSeedState(deviceID: "test")
        #expect(reopened.articleState[article.id]?.isRead?.value == false)
        #expect(reopened.generation == older.generation + 1)
    }

    @Test func failedPublicationKeepsTheDurableOutboxWithoutReplayingOldContent() async throws {
        let storage = ReaderStorage(appLocalDirectory: root)
        let database = root.appendingPathComponent("database")
        let replica = try ReplicaStore(syncDirectory: root, deviceID: "test", databaseDirectory: database)
        defer { try? FileManager.default.removeItem(at: root) }
        let blocker = root.appendingPathComponent(".nook")
        try Data().write(to: blocker)
        let store = ReaderStore._makeForTesting(storage: storage, replicaStore: replica)
        store.articles = [article]
        store.createFolder("folder")
        await store._waitForSavesForTesting()
        #expect(storage.loadOwnContentShard(deviceID: "test") == nil)
        try FileManager.default.removeItem(at: blocker)
        try replica.publishIfNeeded(to: storage)
        #expect(storage.loadOwnContentShard(deviceID: "test")?.articles[article.id]?.value.title == "1")

        var newer = article
        newer.title = "2"
        let updated = ReaderLibrary(feeds: [], articles: [newer], lastRefreshedAt: nil, folders: [])
        _ = try replica.recordLocal(updated, retainBodies: [])
        store.flushPendingShardSave()
        await store._waitForSavesForTesting()
        try replica.publishIfNeeded(to: storage)
        #expect(storage.loadOwnContentShard(deviceID: "test")?.articles[article.id]?.value.title == "2")
    }

    @Test(arguments: [true, false])
    func editDuringRetryWinsWhetherOldWriteSucceedsOrFails(failOld: Bool) async {
        let queue = ReaderSaveQueue<Int>()
        var attempts: [Int] = []
        queue.pending = 1
        queue.flush { value in
            attempts.append(value)
            guard attempts.count == 1 else { return }
            throw CocoaError(.fileWriteNoPermission)
        }
        await queue.task?.value
        #expect(attempts == [1])
        #expect(queue.pending == 1)

        var saved: Int?
        queue.flush { value in
            attempts.append(value)
            if value == 1 {
                #expect(queue.pending == 1)
                queue.pending = 2
                queue.pending = 3
                if failOld { throw CocoaError(.fileWriteNoPermission) }
            }
            saved = value
        }
        await queue.task?.value
        #expect(attempts == [1, 1, 3])
        #expect(saved == 3)
        #expect(queue.pending == nil)
    }

    @Test func foregroundExitDuringFailedWriteRequestsJustOneRetry() async {
        let queue = ReaderSaveQueue<Int>()
        var attempts = 0
        queue.pending = 1
        queue.flush { _ in
            attempts += 1
            guard attempts <= 2 else { return }
            if attempts == 1 {
                queue.flush { _ in Issue.record("Concurrent writer") }
                queue.flush { _ in Issue.record("Concurrent writer") }
            }
            throw CocoaError(.fileWriteNoPermission)
        }
        await queue.task?.value
        #expect(attempts == 2)
        #expect(queue.pending == 1)
    }

    @Test func localResetDuringFailureDiscardsPendingWrites() async {
        let queue = ReaderSaveQueue<Int>()
        queue.pending = 1
        queue.flush { _ in
            queue.pending = nil
            throw CocoaError(.fileWriteNoPermission)
        }
        await queue.task?.value
        #expect(queue.pending == nil)
    }
}

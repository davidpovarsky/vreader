// Purpose: Unit tests for CoverPickCoordinator — feature #61 WI-2.
// Pins the cover-pick persist contract extracted out of LibraryView /
// LibraryViewSheets: present(for:) targets a book, applyCover(_:) writes
// through CustomCoverStore and bumps coverVersion, and the version
// counter / reset behave as the library + Book Details views expect.

import Testing
import UIKit
@testable import vreader

@MainActor
@Suite("CoverPickCoordinator")
struct CoverPickCoordinatorTests {

    /// A 4x4 opaque test image — small enough to persist instantly.
    private func makeImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(
            size: CGSize(width: 4, height: 4), format: format
        ).image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    private func makeBook(key: String = "epub:cover-coord-test:1024") -> LibraryBookItem {
        LibraryBookItem(
            fingerprintKey: key,
            title: "Cover Test",
            author: nil,
            coverImagePath: nil,
            format: "epub",
            fileByteCount: 1024,
            addedAt: Date(timeIntervalSince1970: 1_700_000_000),
            lastOpenedAt: nil,
            isFavorite: false,
            totalReadingSeconds: 0,
            averagePagesPerHour: nil,
            averageWordsPerMinute: nil
        )
    }

    /// A unique temp directory so tests never touch the real App Support
    /// covers directory.
    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("coverpick-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func presentSetsBookForCover() {
        let coordinator = CoverPickCoordinator()
        #expect(coordinator.bookForCover == nil)
        let book = makeBook()
        coordinator.present(for: book)
        #expect(coordinator.bookForCover == book)
    }

    @Test func applyCoverPersistsThroughStoreAndBumpsVersion() {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        coordinator.applyCover(makeImage(), for: book, baseDirectory: dir)

        #expect(CustomCoverStore.hasCover(for: book.fingerprintKey, baseDirectory: dir))
        #expect(coordinator.coverVersion == 1)
    }

    @Test func applyCoverTargetsTheGivenBookNotCurrentState() {
        // The picked-item handler snapshots the book before the async
        // image load, so a retarget (a second present) before the save
        // must NOT redirect the cover onto the newer book.
        let coordinator = CoverPickCoordinator()
        let started = makeBook(key: "epub:retarget-started:1")
        let retargeted = makeBook(key: "epub:retarget-newer:2")
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        coordinator.present(for: started)
        coordinator.present(for: retargeted)   // retarget mid-flight
        coordinator.applyCover(makeImage(), for: started, baseDirectory: dir)

        #expect(CustomCoverStore.hasCover(for: started.fingerprintKey, baseDirectory: dir))
        #expect(!CustomCoverStore.hasCover(for: retargeted.fingerprintKey, baseDirectory: dir))
        #expect(coordinator.coverVersion == 1)
    }

    @Test func bumpCoverVersionIncrements() {
        let coordinator = CoverPickCoordinator()
        coordinator.bumpCoverVersion()
        coordinator.bumpCoverVersion()
        #expect(coordinator.coverVersion == 2)
    }

    @Test func resetClearsTransientPickState() {
        let coordinator = CoverPickCoordinator()
        coordinator.present(for: makeBook())
        coordinator.isPickerPresented = true
        coordinator.reset()
        #expect(coordinator.bookForCover == nil)
        #expect(coordinator.isPickerPresented == false)
        #expect(coordinator.pickedItem == nil)
    }

    @Test func applyCoverBumpsOncePerSuccessfulCall() {
        let coordinator = CoverPickCoordinator()
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        coordinator.applyCover(
            makeImage(), for: makeBook(key: "epub:cover-a:1"), baseDirectory: dir)
        coordinator.applyCover(
            makeImage(), for: makeBook(key: "epub:cover-b:2"), baseDirectory: dir)
        #expect(coordinator.coverVersion == 2)
    }
}

// Request ownership regressions. These are coordinator/storage tests;
// real PhotosPicker callback ordering and presentation still require UI acceptance.
@MainActor
@Suite("CoverPickCoordinator request ownership")
struct CoverPickCoordinatorRequestOwnershipTests {
    private func makeBook(key: String = "epub:cover-request-test:1024") -> LibraryBookItem {
        LibraryBookItem(
            fingerprintKey: key, title: "Cover Request Test", author: nil,
            coverImagePath: nil, format: "epub", fileByteCount: 1024,
            addedAt: Date(timeIntervalSince1970: 1_700_000_000),
            lastOpenedAt: nil, isFavorite: false, totalReadingSeconds: 0,
            averagePagesPerHour: nil, averageWordsPerMinute: nil
        )
    }

    private func makeImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(
            size: CGSize(width: 4, height: 4), format: format
        ).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("cover-request-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func cancelThenRetrySameBookCreatesDistinctDeferredRequest() throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        coordinator.present(for: book)
        let firstRequest = try #require(coordinator.presentationRequestID)

        // System picker cancellation has no pickedItem callback.
        coordinator.isPickerPresented = true
        coordinator.isPickerPresented = false
        #expect(coordinator.pickedItem == nil)
        coordinator.present(for: book)
        let retryRequest = try #require(coordinator.presentationRequestID)

        #expect(coordinator.bookForCover == book)
        #expect(retryRequest != firstRequest)
        // The modifier, not present(for:), still performs deferred presentation.
        #expect(coordinator.isPickerPresented == false)
        #expect(coordinator.coverVersion == 0)
    }

    @Test func olderValidSelectionSavesOriginalBookWithoutClearingNewPicker() throws {
        let coordinator = CoverPickCoordinator()
        let original = makeBook(key: "epub:cover-request-original:1")
        let newer = makeBook(key: "epub:cover-request-newer:2")
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }

        coordinator.present(for: original)
        let originalRequest = try #require(coordinator.presentationRequestID)
        coordinator.present(for: newer)
        let newerRequest = try #require(coordinator.presentationRequestID)
        coordinator.isPickerPresented = true

        // A valid older transfer is allowed to finish for its captured book.
        coordinator.applyCover(makeImage(), for: original, baseDirectory: directory)
        coordinator.reset(ifMatching: originalRequest)

        #expect(CustomCoverStore.loadCover(
            for: original.fingerprintKey, baseDirectory: directory) != nil)
        #expect(!CustomCoverStore.hasCover(
            for: newer.fingerprintKey, baseDirectory: directory))
        #expect(coordinator.bookForCover == newer)
        #expect(coordinator.presentationRequestID == newerRequest)
        #expect(coordinator.isPickerPresented)
        #expect(coordinator.coverVersion == 1)
    }

    @Test func olderCompletionCannotClearNewRequestForSameBook() throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        coordinator.present(for: book)
        let olderRequest = try #require(coordinator.presentationRequestID)
        coordinator.present(for: book)
        let currentRequest = try #require(coordinator.presentationRequestID)
        coordinator.isPickerPresented = true

        coordinator.reset(ifMatching: olderRequest)
        #expect(coordinator.bookForCover == book)
        #expect(coordinator.presentationRequestID == currentRequest)
        #expect(coordinator.isPickerPresented)

        coordinator.reset(ifMatching: currentRequest)
        #expect(coordinator.bookForCover == nil)
        #expect(coordinator.presentationRequestID == nil)
        #expect(coordinator.pickedItem == nil)
        #expect(coordinator.isPickerPresented == false)
    }

    @Test func dismissalBeforeSelectedItemDoesNotDiscardValidTarget() throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }

        coordinator.present(for: book)
        let request = try #require(coordinator.presentationRequestID)
        coordinator.isPickerPresented = true
        coordinator.isPickerPresented = false
        #expect(coordinator.bookForCover == book)
        #expect(coordinator.presentationRequestID == request)

        // Models the valid selection arriving after the presentation binding falls.
        coordinator.applyCover(makeImage(), for: book, baseDirectory: directory)
        coordinator.reset(ifMatching: request)
        #expect(CustomCoverStore.loadCover(
            for: book.fingerprintKey, baseDirectory: directory) != nil)
        #expect(coordinator.bookForCover == nil)
        #expect(coordinator.presentationRequestID == nil)
        #expect(coordinator.isPickerPresented == false)
        #expect(coordinator.coverVersion == 1)
    }

    // These methods invoke the same receiver/presentation binding used by the
    // production native adapter. They do not construct or mock PhotosPickerItem.
    @Test func delayedSelectionAfterRetargetSavesOriginatingBook() async throws {
        let coordinator = CoverPickCoordinator()
        let original = makeBook(key: "epub:late-delivery-original:1")
        let newer = makeBook(key: "epub:late-delivery-newer:2")
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }

        coordinator.present(for: original)
        let requestA = try #require(coordinator.presentationRequest)
        let receiveA = coordinator.makeSelectionReceiver(for: requestA, baseDirectory: directory)
        let presentationA = coordinator.presentationBinding(for: requestA)
        presentationA.wrappedValue = true
        presentationA.wrappedValue = false

        coordinator.present(for: newer)
        let requestB = try #require(coordinator.presentationRequest)
        let presentationB = coordinator.presentationBinding(for: requestB)
        presentationB.wrappedValue = true

        // A's native callback is delivered only after B has become current.
        let pendingTransfer = receiveA({ makeImage() })
        let transferA = try #require(pendingTransfer)
        await transferA.value

        #expect(CustomCoverStore.loadCover(
            for: original.fingerprintKey, baseDirectory: directory) != nil)
        #expect(!CustomCoverStore.hasCover(
            for: newer.fingerprintKey, baseDirectory: directory))
        #expect(coordinator.bookForCover == newer)
        #expect(coordinator.presentationRequestID == requestB.id)
        #expect(coordinator.isPickerPresented)
        #expect(coordinator.coverVersion == 1)
    }

    @Test func delayedSelectionAfterSameBookRetryKeepsRetryActive() async throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }

        coordinator.present(for: book)
        let olderRequest = try #require(coordinator.presentationRequest)
        let receiveOlder = coordinator.makeSelectionReceiver(
            for: olderRequest, baseDirectory: directory)
        coordinator.present(for: book)
        let retry = try #require(coordinator.presentationRequest)
        let retryPresentation = coordinator.presentationBinding(for: retry)
        retryPresentation.wrappedValue = true

        let pendingTransfer = receiveOlder({ makeImage() })
        let transfer = try #require(pendingTransfer)
        await transfer.value

        #expect(olderRequest.id != retry.id)
        #expect(CustomCoverStore.loadCover(
            for: book.fingerprintKey, baseDirectory: directory) != nil)
        #expect(coordinator.presentationRequestID == retry.id)
        #expect(coordinator.bookForCover == book)
        #expect(coordinator.isPickerPresented)
        #expect(coordinator.coverVersion == 1)
    }

    @Test func nilAndDuplicateDeliveryConsumeOnlyOneTransfer() async throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }
        coordinator.present(for: book)
        let request = try #require(coordinator.presentationRequest)
        let firstReceiver = coordinator.makeSelectionReceiver(
            for: request, baseDirectory: directory)
        let anotherReceiver = coordinator.makeSelectionReceiver(
            for: request, baseDirectory: directory)
        var loaderCalls = 0

        #expect(firstReceiver(nil) == nil)
        let pendingTransfer = firstReceiver({
            loaderCalls += 1
            return makeImage()
        })
        let transfer = try #require(pendingTransfer)
        let duplicate = anotherReceiver({
            loaderCalls += 1
            return makeImage()
        })
        #expect(duplicate == nil)
        await transfer.value

        #expect(loaderCalls == 1)
        #expect(coordinator.coverVersion == 1)
        #expect(CustomCoverStore.loadCover(
            for: book.fingerprintKey, baseDirectory: directory) != nil)
        #expect(coordinator.presentationRequest == nil)
        #expect(coordinator.bookForCover == nil)
    }

    @Test func lateNativeDismissalCannotDismissNewRequest() throws {
        let coordinator = CoverPickCoordinator()
        coordinator.present(for: makeBook(key: "epub:old-presentation:1"))
        let requestA = try #require(coordinator.presentationRequest)
        let presentationA = coordinator.presentationBinding(for: requestA)
        presentationA.wrappedValue = true

        let newer = makeBook(key: "epub:new-presentation:2")
        coordinator.present(for: newer)
        let requestB = try #require(coordinator.presentationRequest)
        let presentationB = coordinator.presentationBinding(for: requestB)
        presentationB.wrappedValue = true
        presentationA.wrappedValue = false

        #expect(presentationA.wrappedValue == false)
        #expect(presentationB.wrappedValue)
        #expect(coordinator.isPickerPresented)
        #expect(coordinator.bookForCover == newer)
        #expect(coordinator.presentationRequestID == requestB.id)
    }

    @Test func explicitResetRejectsUndeliveredCallback() throws {
        let coordinator = CoverPickCoordinator()
        let book = makeBook()
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }
        coordinator.present(for: book)
        let request = try #require(coordinator.presentationRequest)
        let receive = coordinator.makeSelectionReceiver(for: request, baseDirectory: directory)
        coordinator.reset()

        let transfer = receive({ makeImage() })
        #expect(transfer == nil)
        #expect(!CustomCoverStore.hasCover(
            for: book.fingerprintKey, baseDirectory: directory))
        #expect(coordinator.coverVersion == 0)
        #expect(coordinator.presentationRequest == nil)
    }

    @Test func failedDelayedDeliveryCannotClearNewerPicker() async throws {
        let coordinator = CoverPickCoordinator()
        let original = makeBook(key: "epub:failed-delivery-original:1")
        let newer = makeBook(key: "epub:failed-delivery-newer:2")
        let directory = makeTempDir()
        defer { try? FileManager.default.removeItem(at: directory) }
        coordinator.present(for: original)
        let requestA = try #require(coordinator.presentationRequest)
        let receiveA = coordinator.makeSelectionReceiver(for: requestA, baseDirectory: directory)
        coordinator.present(for: newer)
        let requestB = try #require(coordinator.presentationRequest)
        let presentationB = coordinator.presentationBinding(for: requestB)
        presentationB.wrappedValue = true

        let pendingTransfer = receiveA({ nil })
        let transferA = try #require(pendingTransfer)
        await transferA.value

        #expect(!CustomCoverStore.hasCover(
            for: original.fingerprintKey, baseDirectory: directory))
        #expect(!CustomCoverStore.hasCover(
            for: newer.fingerprintKey, baseDirectory: directory))
        #expect(coordinator.coverVersion == 0)
        #expect(coordinator.bookForCover == newer)
        #expect(coordinator.presentationRequestID == requestB.id)
        #expect(coordinator.isPickerPresented)
    }
}

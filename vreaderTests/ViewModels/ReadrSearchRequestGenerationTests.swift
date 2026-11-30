import Foundation
import Testing
@testable import vreader

@Suite("Readr search ignores obsolete requests and Return submits current text")
@MainActor
struct ReadrSearchRequestGenerationTests {
    @Test func returningToTheSameQueryDoesNotAcceptTheOldABAResponseOrEndTheNewSpinner() async throws {
        let service = ControlledReadrSearchService()
        let vm = makeViewModel(service)
        vm.query = "needle"
        let old = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        vm.query = "other"
        let middle = Task { await vm.submitFirstResult() }
        await service.waitForCalls(2)
        vm.query = "needle"
        let latest = Task { await vm.submitFirstResult() }
        await service.waitForCalls(3)

        await service.complete(0, with: try page("obsolete"))
        #expect(await old.value == nil)
        #expect(vm.results.isEmpty)
        #expect(vm.isSearching)
        await service.fail(1)
        #expect(await middle.value == nil)
        #expect(vm.errorMessage == nil)
        #expect(vm.isSearching)
        await service.complete(2, with: try page("current"))
        #expect(await latest.value?.id == "current")
        #expect(vm.results.map(\.id) == ["current"])
        #expect(!vm.isSearching)
        vm.cancelPendingSearch()
    }

    @Test func returnBeforeDebounceSearchesCurrentQueryAndEmptyReturnDoesNotNavigate() async throws {
        let service = ControlledReadrSearchService()
        let vm = makeViewModel(service)
        vm.query = "fresh"
        let submitted = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        #expect(await service.calls[0].query == "fresh")
        await service.complete(0, with: try page("fresh-result"))
        #expect(await submitted.value?.id == "fresh-result")
        vm.query = "  "
        #expect(await vm.submitFirstResult() == nil)
        #expect(await service.calls.count == 1)
        #expect(vm.results.isEmpty)
    }

    @Test func stalePaginationFailureCannotRollBackANewerQueryPage() async throws {
        let service = ControlledReadrSearchService()
        let vm = makeViewModel(service)
        vm.query = "old"
        let first = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        await service.complete(0, with: try page("old-0", hasMore: true))
        _ = await first.value
        let oldMore = Task { await vm.loadMore() }
        await service.waitForCalls(2)

        vm.query = "new"
        let new = Task { await vm.submitFirstResult() }
        await service.waitForCalls(3)
        await service.complete(2, with: try page("new-0", hasMore: true))
        _ = await new.value
        let newMore = Task { await vm.loadMore() }
        await service.waitForCalls(4)
        await service.complete(3, with: try page("new-1", index: 1, hasMore: true))
        await newMore.value
        await service.fail(1)
        await oldMore.value
        #expect(vm.results.map(\.id) == ["new-0", "new-1"])
        #expect(vm.errorMessage == nil)

        let last = Task { await vm.loadMore() }
        await service.waitForCalls(5)
        #expect(await service.calls[4].page == 2)
        await service.complete(4, with: try page("new-2", index: 2))
        await last.value
        #expect(vm.results.map(\.id) == ["new-0", "new-1", "new-2"])
        vm.cancelPendingSearch()
    }

    @Test func dismissalInvalidatesAnAlreadyRunningSubmitWithoutPublishingOrNavigating() async throws {
        let service = ControlledReadrSearchService()
        let vm = makeViewModel(service)
        vm.query = "needle"
        let pending = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        vm.cancelPendingSearch()
        await service.complete(0, with: try page("too-late"))
        #expect(await pending.value == nil)
        #expect(vm.results.isEmpty)
        #expect(!vm.isSearching)
    }

    @Test func unavailableSourceCannotQueryACachedIndexAndRecoversAfterUnlock() async throws {
        let service = ControlledReadrSearchService()
        let vm = SearchViewModel(searchService: service, bookFingerprint: Self.fingerprint,
            debounceInterval: .seconds(3600), sourceUnavailableReason: "Unlock this PDF to search.")
        vm.query = "needle"
        vm.retriggerIfNeeded()
        await vm.loadMore()
        #expect(await vm.submitFirstResult() == nil)
        #expect(await service.calls.isEmpty)
        #expect(!vm.isSearching)
        #expect(!vm.noResultsFound)
        #expect(vm.sourceUnavailableReason != nil)

        vm.setSourceUnavailableReason(nil)
        let ready = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        await service.complete(0, with: try page("unlocked"))
        #expect(await ready.value?.id == "unlocked")
        #expect(vm.sourceUnavailableReason == nil)
    }

    @Test func RevokedPermissionClearsCachedResultsAndRejectsInFlightRows() async throws {
        let service = ControlledReadrSearchService()
        let vm = makeViewModel(service)
        vm.query = "needle"
        let ready = Task { await vm.submitFirstResult() }
        await service.waitForCalls(1)
        await service.complete(0, with: try page("cached", hasMore: true))
        _ = await ready.value
        #expect(vm.results.count == 1)
        let pending = Task { await vm.loadMore() }
        await service.waitForCalls(2)

        vm.setSourceUnavailableReason("This PDF does not permit text search.")
        #expect(vm.results.isEmpty)
        #expect(!vm.hasMore)
        #expect(!vm.isSearching)
        await service.complete(1, with: try page("too-late", index: 1))
        await pending.value
        #expect(vm.results.isEmpty)
        vm.retriggerIfNeeded()
        #expect(await vm.submitFirstResult() == nil)
        #expect(await service.calls.count == 2)
    }

    private func makeViewModel(_ service: ControlledReadrSearchService) -> SearchViewModel {
        SearchViewModel(searchService: service, bookFingerprint: Self.fingerprint,
            debounceInterval: .seconds(3600))
    }

    private func page(_ id: String, index: Int = 0, hasMore: Bool = false) throws -> SearchResultPage {
        let locator = try #require(LocatorFactory.pdf(fingerprint: Self.fingerprint, page: index))
        return SearchResultPage(results: [SearchResult(id: id, snippet: id,
            locator: locator, sourceContext: "Page \(index + 1)")], page: index,
            hasMore: hasMore, totalEstimate: nil)
    }

    private static let fingerprint = DocumentFingerprint(contentSHA256: String(repeating: "c", count: 64),
        fileByteCount: 100, format: .pdf)
}

private actor ControlledReadrSearchService: SearchProviding {
    struct Call: Sendable { let query: String; let page: Int }
    private(set) var calls: [Call] = []
    private var pending: [Int: CheckedContinuation<SearchResultPage, any Error>] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []

    func search(query: String, bookFingerprint: DocumentFingerprint,
                page: Int, pageSize: Int) async throws -> SearchResultPage {
        let index = calls.count
        calls.append(Call(query: query, page: page))
        return try await withCheckedThrowingContinuation { continuation in
            pending[index] = continuation
            let ready = waiters.filter { $0.0 <= calls.count }
            waiters.removeAll { $0.0 <= calls.count }
            ready.forEach { $0.1.resume() }
        }
    }
    func waitForCalls(_ count: Int) async {
        if calls.count >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }
    func complete(_ index: Int, with page: SearchResultPage) { pending.removeValue(forKey: index)?.resume(returning: page) }
    func fail(_ index: Int) { pending.removeValue(forKey: index)?.resume(throwing: Failure.failed) }
    func indexBook(fingerprint: DocumentFingerprint, textUnits: [TextUnit], segmentBaseOffsets: [Int: Int]?) async throws {}
    func removeIndex(fingerprint: DocumentFingerprint) async throws {}
    func isIndexed(fingerprint: DocumentFingerprint) async -> Bool { true }
    private enum Failure: Error { case failed }
}

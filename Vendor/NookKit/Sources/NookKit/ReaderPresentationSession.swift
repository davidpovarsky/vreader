import Foundation
import Observation

/// Transient article presentation for one library/window.
///
/// The shared ReaderStore remains responsible for library data, preferences and
/// persistence. A caller supplies real articles, a captured source order and
/// qualified lookup results. This owner keeps one current Article snapshot and
/// IDs for its neighbours; it does not retain a second library of article bodies.
/// SwiftUI consumer lifetimes and Store lookup adapters are separate integration
/// work. This type alone does not change the existing reader's presentation.
@MainActor
@Observable
public final class ReaderPresentationSession {
    public enum Direction: Sendable {
        case previous
        case next
    }

    /// A failed lookup is not evidence that an article was deleted.
    public enum Lookup: Sendable {
        case found(Article)
        case removed
        case unavailable
    }

    /// An opaque, single-use qualification for a presentation completion.
    /// These values are control-flow identities, never persisted article IDs.
    public struct RequestToken: Hashable, Sendable {
        fileprivate let ownerID: UUID
        fileprivate let revision: UInt64
    }

    public var currentArticleID: Article.ID? { currentSnapshot?.id }
    public private(set) var orderedIDs: [Article.ID] = []
    public private(set) var browserMode: ReaderViewMode?

    private var currentSnapshot: Article?
    @ObservationIgnored private let ownerID = UUID()
    @ObservationIgnored private var revision: UInt64 = 0

    public init() {}

    /// Capture the actual source order. An article outside that source has no
    /// qualified neighbours, so it opens as a singleton rather than borrowing a
    /// different window's current list.
    public func open(_ article: Article, orderedIDs: [Article.ID]) {
        var seen = Set<Article.ID>()
        let uniqueIDs = orderedIDs.filter { seen.insert($0).inserted }
        invalidateRequests()
        currentSnapshot = article
        self.orderedIDs = seen.contains(article.id) ? uniqueIDs : [article.id]
        browserMode = nil
    }

    public func closeReader() {
        invalidateRequests()
        currentSnapshot = nil
        orderedIDs = []
        browserMode = nil
    }

    /// Leaving a surface need not discard its reader route. It does dismiss
    /// transient browser presentation and supersede pending presentation work.
    public func suspendSurface() {
        invalidateRequests()
        browserMode = nil
    }

    /// Prefer current domain data while preserving the existing compact-reader
    /// snapshot fallback only for genuinely unavailable data. Reads do not
    /// reconcile removal or replace the captured snapshot.
    public func resolvedCurrent(using lookup: (Article.ID) -> Lookup) -> Article? {
        guard let snapshot = currentSnapshot else { return nil }
        let expectedRevision = revision
        let result = lookup(snapshot.id)
        guard revision == expectedRevision else { return nil }
        switch result {
        case .found(let article):
            return article.id == snapshot.id ? article : nil
        case .removed:
            return nil
        case .unavailable:
            return snapshot
        }
    }

    /// Use this route's captured order for both previews and actions. Only
    /// confirmed removals may be skipped; an unavailable or mismatched neighbour
    /// stops traversal. No global list, wrap or first-row fallback is consulted.
    public func neighbour(
        _ direction: Direction,
        using lookup: (Article.ID) -> Lookup
    ) -> Article? {
        let expectedRevision = revision
        let queue = orderedIDs
        guard let current = resolvedCurrent(using: lookup),
              revision == expectedRevision,
              let currentIndex = queue.firstIndex(of: current.id) else { return nil }
        let step = direction == .next ? 1 : -1
        var index = currentIndex + step
        while queue.indices.contains(index) {
            let id = queue[index]
            let result = lookup(id)
            guard revision == expectedRevision else { return nil }
            switch result {
            case .found(let article):
                return article.id == id ? article : nil
            case .removed:
                index += step
            case .unavailable:
                return nil
            }
        }
        return nil
    }

    @discardableResult
    public func advance(
        _ direction: Direction,
        lookup: (Article.ID) -> Lookup,
        browserModeFor: (Article) -> ReaderViewMode
    ) -> Bool {
        let expectedRevision = revision
        guard let target = neighbour(direction, using: lookup),
              revision == expectedRevision else { return false }

        let nextMode: ReaderViewMode?
        if browserMode != nil {
            nextMode = browserModeFor(target)
        } else {
            nextMode = nil
        }
        // A synchronous resolver can re-enter this owner. Neither the lookup
        // nor the preference callback may commit over a newer route/request.
        guard revision == expectedRevision else { return false }
        invalidateRequests()
        currentSnapshot = target
        browserMode = nextMode
        return true
    }

    public func openBrowser(
        for article: Article,
        orderedIDs: [Article.ID],
        mode: ReaderViewMode
    ) {
        open(article, orderedIDs: orderedIDs)
        browserMode = mode
    }

    public func dismissBrowser() {
        invalidateRequests()
        browserMode = nil
    }

    public func toggleBrowserMode() {
        guard let mode = browserMode else { return }
        invalidateRequests()
        browserMode = mode == .reader ? .original : .reader
    }

    public func beginRequest() -> RequestToken {
        invalidateRequests()
        return RequestToken(ownerID: ownerID, revision: revision)
    }

    public func isCurrent(_ token: RequestToken) -> Bool {
        token.ownerID == ownerID && token.revision == revision
    }

    /// Consume a qualified completion without changing the presented article.
    /// A caller can use this for its original error presentation path.
    @discardableResult
    public func finishRequest(_ token: RequestToken) -> Bool {
        guard isCurrent(token) else { return false }
        invalidateRequests()
        return true
    }

    /// The domain save has already occurred outside this owner. Only its current
    /// presentation request may open the real returned article, exactly once.
    @discardableResult
    public func acceptSavedArticle(
        _ article: Article,
        orderedIDs: [Article.ID],
        token: RequestToken
    ) -> Bool {
        guard isCurrent(token) else { return false }
        open(article, orderedIDs: orderedIDs)
        return true
    }

    /// Supply explicit domain deletion evidence. A mere lookup miss must never
    /// be converted into this operation by a host adapter.
    public func articleWasRemoved(_ id: Article.ID) {
        if currentArticleID == id {
            closeReader()
        } else if let index = orderedIDs.firstIndex(of: id) {
            invalidateRequests()
            orderedIDs.remove(at: index)
        }
    }

    private func invalidateRequests() {
        revision &+= 1
    }
}

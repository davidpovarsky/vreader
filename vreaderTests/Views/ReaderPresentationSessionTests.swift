import Foundation
import Synchronization
import Testing
@testable import NookKit

// Contract tests for WI1 plan b3a51e17b6e2906ad195460b1f8a3eccb3da50e60b505c601db44128d02a6ba1.
// Article and ReaderViewMode come from the original NookKit production sources.
// Lookup closures supply this component's explicit inputs; they do not simulate
// ReaderStore, offline resolution, SwiftUI navigation, or application acceptance.
// The first run intentionally has no ReaderPresentationSession implementation:
// a missing-type compile-RED is TDD evidence, not reproduction of a UI defect.

@Suite("Reader presentation ownership and qualified transitions")
@MainActor
struct ReaderPresentationSessionTests {
    @Test func newOwnerHasNoImplicitSelectionOrBrowser() {
        let owner = ReaderPresentationSession()
        let other = article("other")
        var calls = 0
        let resolve: (Article.ID) -> ReaderPresentationSession.Lookup = { _ in
            calls += 1
            return .found(other)
        }

        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: resolve) == nil)
        #expect(owner.neighbour(.next, using: resolve) == nil)
        #expect(owner.neighbour(.previous, using: resolve) == nil)
        #expect(calls == 0)
    }

    @Test func twoOwnersKeepIndependentRoutesQueuesBrowsersAndRequests() {
        let first = ReaderPresentationSession()
        let second = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let x = article("x")
        let y = article("y")
        first.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        second.openBrowser(for: x, orderedIDs: ["x", "y"], mode: .reader)
        let secondToken = second.beginRequest()

        let advanced = first.advance(
            .next, lookup: lookup([a, b]), browserModeFor: { _ in .reader }
        )
        #expect(advanced)
        #expect(first.currentArticleID == b.id)
        first.closeReader()

        #expect(second.currentArticleID == x.id)
        #expect(second.orderedIDs == ["x", "y"])
        #expect(second.browserMode == .reader)
        #expect(second.resolvedCurrent(using: { _ in .unavailable }) == x)
        #expect(second.neighbour(.next, using: lookup([x, y])) == y)
        #expect(second.isCurrent(secondToken))
    }

    @Test func openPreservesCapturedOrderAndDeduplicatesFirstOccurrences() {
        let owner = ReaderPresentationSession()
        let a = article("a", publishedAt: 300)
        let b = article("b", publishedAt: 100)
        let c = article("c", publishedAt: 200)
        var capturedOrder = ["c", "a", "b", "a", "c", "b"]
        owner.open(b, orderedIDs: capturedOrder)
        capturedOrder = ["b", "c", "a"]

        #expect(owner.currentArticleID == b.id)
        #expect(owner.orderedIDs == ["c", "a", "b"])
        #expect(owner.orderedIDs != capturedOrder)
        #expect(owner.neighbour(.previous, using: lookup([a, b, c])) == a)
        #expect(owner.neighbour(.next, using: lookup([a, b, c])) == nil)
    }

    @Test func missingOpenedIDUsesOnlyTheOpenedArticleAsItsQueue() {
        let a = article("a")
        let other = article("other")
        let orders: [[Article.ID]] = [[], ["other"], ["other", "other"]]
        for order in orders {
            let owner = ReaderPresentationSession()
            owner.open(a, orderedIDs: order)

            #expect(owner.orderedIDs == [a.id])
            #expect(owner.neighbour(.next, using: lookup([a, other])) == nil)
            #expect(owner.neighbour(.previous, using: lookup([a, other])) == nil)
        }
    }

    @Test func explicitOpenClosesBrowserAndInvalidatesAnOlderRequest() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let refreshed = article("a", title: "Reopened article")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let token = owner.beginRequest()

        owner.open(refreshed, orderedIDs: ["a"])

        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a"])
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == refreshed)
        #expect(!owner.isCurrent(token))
    }

    @Test func currentLookupPrefersLiveValueWithoutReplacingTheSnapshotOrToken() {
        let owner = ReaderPresentationSession()
        let original = article("a", title: "Captured title")
        var refreshed = original
        refreshed.title = "Live title"
        refreshed.bodyParagraphs = ["Live body"]
        refreshed.isRead = true
        owner.open(original, orderedIDs: ["a", "b"])
        let token = owner.beginRequest()

        let live = owner.resolvedCurrent(using: { _ in .found(refreshed) })
        let fallback = owner.resolvedCurrent(using: { _ in .unavailable })

        #expect(live == refreshed)
        #expect(fallback == original)
        #expect(owner.currentArticleID == original.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.isCurrent(token))
    }

    @Test func removedOrMismatchedCurrentLookupDoesNotResurrectOrMutateRoute() {
        let a = article("a")
        let wrong = article("wrong")
        let results: [ReaderPresentationSession.Lookup] = [.removed, .found(wrong)]
        for result in results {
            let owner = ReaderPresentationSession()
            owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
            let token = owner.beginRequest()

            #expect(owner.resolvedCurrent(using: { _ in result }) == nil)
            #expect(owner.currentArticleID == a.id)
            #expect(owner.orderedIDs == ["a", "b"])
            #expect(owner.browserMode == .original)
            #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
            #expect(owner.isCurrent(token))
        }
    }

    @Test func previewsAndActionsUseTheSameNextAndPreviousOrder() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let c = article("c")
        let resolve = lookup([a, b, c])
        owner.open(b, orderedIDs: ["a", "b", "c"])
        let token = owner.beginRequest()

        #expect(owner.neighbour(.previous, using: resolve) == a)
        #expect(owner.neighbour(.next, using: resolve) == c)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.isCurrent(token))

        let next = owner.advance(.next, lookup: resolve, browserModeFor: { _ in .original })
        #expect(next)
        #expect(owner.currentArticleID == c.id)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == c)
        #expect(owner.orderedIDs == ["a", "b", "c"])
        #expect(!owner.isCurrent(token))
        #expect(owner.neighbour(.previous, using: resolve) == b)
        #expect(owner.neighbour(.next, using: resolve) == nil)

        let previous = owner.advance(
            .previous, lookup: resolve, browserModeFor: { _ in .original }
        )
        #expect(previous)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.orderedIDs == ["a", "b", "c"])
    }

    @Test func edgesDoNotWrapAndFailedStepsPreserveBrowserAndRequest() {
        let a = article("a")
        let b = article("b")
        let edges: [(Article, ReaderPresentationSession.Direction)] = [
            (a, .previous), (b, .next)
        ]
        for (current, direction) in edges {
            let owner = ReaderPresentationSession()
            owner.openBrowser(for: current, orderedIDs: ["a", "b"], mode: .original)
            let token = owner.beginRequest()
            var modeCalls = 0

            let advanced = owner.advance(
                direction,
                lookup: lookup([a, b]),
                browserModeFor: { _ in
                    modeCalls += 1
                    return .reader
                }
            )

            #expect(!advanced)
            #expect(owner.currentArticleID == current.id)
            #expect(owner.orderedIDs == ["a", "b"])
            #expect(owner.browserMode == .original)
            #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == current)
            #expect(owner.isCurrent(token))
            #expect(modeCalls == 0)
        }
    }

    @Test func emptyOwnerCannotAdvanceToAnUnrelatedAvailableArticle() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let token = owner.beginRequest()
        var lookupCalls = 0
        var modeCalls = 0
        let advanced = owner.advance(
            .next,
            lookup: { _ in
                lookupCalls += 1
                return .found(a)
            },
            browserModeFor: { _ in
                modeCalls += 1
                return .original
            }
        )

        #expect(!advanced)
        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
        #expect(owner.isCurrent(token))
        #expect(lookupCalls == 0)
        #expect(modeCalls == 0)
    }

    @Test func confirmedRemovedNeighboursAreSkippedInBothDirections() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let resolve: (Article.ID) -> ReaderPresentationSession.Lookup = { id in
            switch id {
            case a.id: return .found(a)
            case b.id: return .found(b)
            case "gone1", "gone2": return .removed
            default: return .unavailable
            }
        }
        owner.open(a, orderedIDs: ["a", "gone1", "gone2", "b"])
        let token = owner.beginRequest()

        #expect(owner.neighbour(.next, using: resolve) == b)
        #expect(owner.orderedIDs == ["a", "gone1", "gone2", "b"])
        #expect(owner.isCurrent(token))
        let next = owner.advance(.next, lookup: resolve, browserModeFor: { _ in .reader })
        #expect(next)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.neighbour(.previous, using: resolve) == a)
        let previous = owner.advance(
            .previous, lookup: resolve, browserModeFor: { _ in .reader }
        )
        #expect(previous)
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "gone1", "gone2", "b"])
    }

    @Test func unavailableOrMismatchedNeighbourStopsBeforeLaterArticles() {
        let a = article("a")
        let b = article("b")
        let wrong = article("wrong")
        let barriers: [ReaderPresentationSession.Lookup] = [.unavailable, .found(wrong)]
        for barrier in barriers {
            let owner = ReaderPresentationSession()
            owner.openBrowser(for: a, orderedIDs: ["a", "barrier", "b"], mode: .reader)
            let token = owner.beginRequest()
            var requested: [Article.ID] = []
            var modeCalls = 0
            let resolve: (Article.ID) -> ReaderPresentationSession.Lookup = { id in
                requested.append(id)
                switch id {
                case a.id: return .found(a)
                case "barrier": return barrier
                case b.id: return .found(b)
                default: return .unavailable
                }
            }

            #expect(owner.neighbour(.next, using: resolve) == nil)
            let advanced = owner.advance(
                .next, lookup: resolve,
                browserModeFor: { _ in
                    modeCalls += 1
                    return .original
                }
            )

            #expect(!advanced)
            #expect(!requested.contains(b.id))
            #expect(owner.currentArticleID == a.id)
            #expect(owner.orderedIDs == ["a", "barrier", "b"])
            #expect(owner.browserMode == .reader)
            #expect(owner.isCurrent(token))
            #expect(modeCalls == 0)
        }
    }

    @Test func removedOrMismatchedCurrentCannotAdvanceToAnotherQueueItem() {
        let a = article("a")
        let b = article("b")
        let invalidCurrent: [ReaderPresentationSession.Lookup] = [.removed, .found(b)]
        for current in invalidCurrent {
            let owner = ReaderPresentationSession()
            owner.open(a, orderedIDs: ["a", "b"])
            let token = owner.beginRequest()
            var requested: [Article.ID] = []
            let resolve: (Article.ID) -> ReaderPresentationSession.Lookup = { id in
                requested.append(id)
                return id == a.id ? current : .found(b)
            }

            #expect(owner.neighbour(.next, using: resolve) == nil)
            let advanced = owner.advance(
                .next, lookup: resolve, browserModeFor: { _ in .reader }
            )
            #expect(!advanced)
            #expect(!requested.contains(b.id))
            #expect(owner.currentArticleID == a.id)
            #expect(owner.orderedIDs == ["a", "b"])
            #expect(owner.isCurrent(token))
        }
    }

    @Test func unavailableCurrentSnapshotStillAllowsAResolvedNeighbour() {
        let owner = ReaderPresentationSession()
        let a = article("a", title: "Captured offline article")
        let b = article("b", title: "Resolved destination")
        owner.open(a, orderedIDs: ["a", "b"])
        let resolve: (Article.ID) -> ReaderPresentationSession.Lookup = { id in
            id == b.id ? .found(b) : .unavailable
        }

        #expect(owner.resolvedCurrent(using: resolve) == a)
        #expect(owner.neighbour(.next, using: resolve) == b)
        let advanced = owner.advance(.next, lookup: resolve, browserModeFor: { _ in .reader })
        #expect(advanced)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == b)
    }

    @Test func browserOpenIsAnExplicitOpenWithItsOwnSuppliedMode() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        owner.open(a, orderedIDs: ["a"])
        let token = owner.beginRequest()

        owner.openBrowser(for: b, orderedIDs: ["c", "b", "c", "b"], mode: .original)

        #expect(owner.currentArticleID == b.id)
        #expect(owner.orderedIDs == ["c", "b"])
        #expect(owner.browserMode == .original)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == b)
        #expect(!owner.isCurrent(token))
    }

    @Test func presentedBrowserModeTogglesBothWaysAndInvalidatesRequests() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let first = owner.beginRequest()
        owner.toggleBrowserMode()

        #expect(owner.browserMode == .reader)
        #expect(!owner.isCurrent(first))
        let second = owner.beginRequest()
        owner.toggleBrowserMode()

        #expect(owner.browserMode == .original)
        #expect(!owner.isCurrent(second))
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
    }

    @Test func togglingDismissedBrowserDoesNotCreateOneOrInvalidateRequest() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.open(a, orderedIDs: ["a"])
        let token = owner.beginRequest()

        owner.toggleBrowserMode()

        #expect(owner.browserMode == nil)
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a"])
        #expect(owner.isCurrent(token))
    }

    @Test func dismissAlwaysInvalidatesRequestsAndPreservesTheReader() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let presented = owner.beginRequest()
        owner.dismissBrowser()

        #expect(owner.browserMode == nil)
        #expect(!owner.isCurrent(presented))
        let alreadyDismissed = owner.beginRequest()
        owner.dismissBrowser()

        #expect(!owner.isCurrent(alreadyDismissed))
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
        #expect(owner.browserMode == nil)
    }

    @Test func browserAdvanceResolvesModeForTheExactLiveDestination() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b", title: "Fresh destination", publishedAt: 900)
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let token = owner.beginRequest()
        var modeArticles: [Article] = []

        let advanced = owner.advance(
            .next, lookup: lookup([a, b]),
            browserModeFor: { target in
                modeArticles.append(target)
                return .reader
            }
        )

        #expect(advanced)
        #expect(modeArticles == [b])
        #expect(owner.currentArticleID == b.id)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == b)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == .reader)
        #expect(!owner.isCurrent(token))
    }

    @Test func closedBrowserAdvanceDoesNotConsultBrowserPreferences() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        owner.open(a, orderedIDs: ["a", "b"])
        var modeCalls = 0

        let advanced = owner.advance(
            .next, lookup: lookup([a, b]),
            browserModeFor: { _ in
                modeCalls += 1
                return .original
            }
        )

        #expect(advanced)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.browserMode == nil)
        #expect(modeCalls == 0)
    }

    @Test func closeClearsAllPresentationStateAndInvalidatesEvenWhenAlreadyEmpty() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .reader)
        let opened = owner.beginRequest()
        owner.closeReader()

        #expect(!owner.isCurrent(opened))
        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: { _ in .found(a) }) == nil)
        let empty = owner.beginRequest()
        owner.closeReader()
        #expect(!owner.isCurrent(empty))
    }

    @Test func suspendPreservesRouteAndSnapshotButDismissesAndInvalidates() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let first = owner.beginRequest()
        owner.suspendSurface()

        #expect(!owner.isCurrent(first))
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
        #expect(owner.browserMode == nil)
        let second = owner.beginRequest()
        owner.suspendSurface()

        #expect(!owner.isCurrent(second))
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == nil)
    }

    @Test func consecutiveRequestsHaveDistinctTokensAndOnlyTheLatestIsCurrent() {
        let owner = ReaderPresentationSession()
        let first = owner.beginRequest()
        let second = owner.beginRequest()

        #expect(first != second)
        #expect(Set([first, second]).count == 2)
        #expect(!owner.isCurrent(first))
        #expect(owner.isCurrent(second))
        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
    }

    @Test func foreignTokensAreRejectedEvenAtMatchingOwnerRevisions() {
        let first = ReaderPresentationSession()
        let second = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let saved = article("saved")
        first.openBrowser(for: a, orderedIDs: ["a"], mode: .reader)
        second.openBrowser(for: b, orderedIDs: ["b"], mode: .original)
        let firstToken = first.beginRequest()
        let secondToken = second.beginRequest()

        #expect(firstToken != secondToken)
        #expect(!first.isCurrent(secondToken))
        #expect(!second.isCurrent(firstToken))
        let finished = second.finishRequest(firstToken)
        let accepted = second.acceptSavedArticle(
            saved, orderedIDs: ["saved"], token: firstToken
        )

        #expect(!finished)
        #expect(!accepted)
        #expect(second.currentArticleID == b.id)
        #expect(second.orderedIDs == ["b"])
        #expect(second.browserMode == .original)
        #expect(first.isCurrent(firstToken))
        #expect(second.isCurrent(secondToken))
    }

    @Test func finishConsumesOnlyCurrentRequestWithoutChangingPresentation() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let stale = owner.beginRequest()
        let current = owner.beginRequest()

        let staleFinish = owner.finishRequest(stale)
        #expect(!staleFinish)
        #expect(owner.isCurrent(current))
        let acceptedFinish = owner.finishRequest(current)
        let duplicateFinish = owner.finishRequest(current)

        #expect(acceptedFinish)
        #expect(!duplicateFinish)
        #expect(!owner.isCurrent(current))
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == .original)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
    }

    @Test func acceptedSaveOpensRealArticleAndRejectsDuplicateSuccessAndLateError() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let saved = article("saved", title: "Saved result")
        let duplicate = article("duplicate")
        owner.openBrowser(for: a, orderedIDs: ["a"], mode: .original)
        let token = owner.beginRequest()

        let accepted = owner.acceptSavedArticle(
            saved, orderedIDs: ["saved", "after", "saved"], token: token
        )
        let duplicateSuccess = owner.acceptSavedArticle(
            duplicate, orderedIDs: ["duplicate"], token: token
        )
        let lateError = owner.finishRequest(token)

        #expect(accepted)
        #expect(!duplicateSuccess)
        #expect(!lateError)
        #expect(!owner.isCurrent(token))
        #expect(owner.currentArticleID == saved.id)
        #expect(owner.orderedIDs == ["saved", "after"])
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == saved)
    }

    @Test func staleSaveCannotReplaceRouteOrConsumeTheNewerRequest() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let saved = article("saved")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .reader)
        let stale = owner.beginRequest()
        let current = owner.beginRequest()

        let accepted = owner.acceptSavedArticle(
            saved, orderedIDs: ["saved"], token: stale
        )

        #expect(!accepted)
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == .reader)
        #expect(owner.isCurrent(current))
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
    }

    @Test func explicitCurrentRemovalClosesAndDoesNotUseAnyRemainingFallback() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let token = owner.beginRequest()

        owner.articleWasRemoved(a.id)

        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
        #expect(!owner.isCurrent(token))
        #expect(owner.resolvedCurrent(using: { _ in .found(a) }) == nil)
        #expect(owner.neighbour(.next, using: lookup([a, b])) == nil)
    }

    @Test func explicitNoncurrentRemovalOnlyPrunesItsQueueEntryAndInvalidates() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let c = article("c")
        owner.openBrowser(for: a, orderedIDs: ["b", "a", "c"], mode: .original)
        let token = owner.beginRequest()

        owner.articleWasRemoved("b")

        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "c"])
        #expect(owner.browserMode == .original)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
        #expect(owner.neighbour(.next, using: lookup([a, c])) == c)
        #expect(owner.neighbour(.previous, using: lookup([a, c])) == nil)
        #expect(!owner.isCurrent(token))
    }

    @Test func unrelatedRemovalLeavesPresentationAndPendingRequestUnchanged() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .reader)
        let token = owner.beginRequest()

        owner.articleWasRemoved("unrelated")

        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == .reader)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == a)
        #expect(owner.isCurrent(token))
    }

    @Test func reentrantCurrentLookupCannotOverwriteAReplacementRoute() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let replacement = article("replacement")
        owner.open(a, orderedIDs: ["a", "b"])
        let token = owner.beginRequest()

        let advanced = owner.advance(
            .next,
            lookup: { id in
                if id == a.id {
                    owner.open(replacement, orderedIDs: ["replacement", "later"])
                    return .found(a)
                }
                return id == b.id ? .found(b) : .unavailable
            },
            browserModeFor: { _ in .original }
        )

        #expect(!advanced)
        #expect(owner.currentArticleID == replacement.id)
        #expect(owner.orderedIDs == ["replacement", "later"])
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == replacement)
        #expect(!owner.isCurrent(token))
    }

    @Test func reentrantNeighbourLookupCannotOverwriteANewerBrowserPresentation() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let replacement = article("replacement")
        owner.open(a, orderedIDs: ["a", "b"])
        var modeCalls = 0

        let advanced = owner.advance(
            .next,
            lookup: { id in
                if id == b.id {
                    owner.openBrowser(
                        for: replacement,
                        orderedIDs: ["replacement", "later"],
                        mode: .original
                    )
                    return .found(b)
                }
                return id == a.id ? .found(a) : .unavailable
            },
            browserModeFor: { _ in
                modeCalls += 1
                return .reader
            }
        )

        #expect(!advanced)
        #expect(owner.currentArticleID == replacement.id)
        #expect(owner.orderedIDs == ["replacement", "later"])
        #expect(owner.browserMode == .original)
        #expect(modeCalls == 0)
    }

    @Test func reentrantLookupRequestRevisionRejectsStepEvenIfArticleIDIsUnchanged() throws {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        owner.open(a, orderedIDs: ["a", "b"])
        var newerToken: ReaderPresentationSession.RequestToken?

        let advanced = owner.advance(
            .next,
            lookup: { id in
                if id == b.id {
                    newerToken = owner.beginRequest()
                    return .found(b)
                }
                return id == a.id ? .found(a) : .unavailable
            },
            browserModeFor: { _ in .reader }
        )

        let token = try #require(newerToken)
        #expect(!advanced)
        #expect(owner.currentArticleID == a.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == nil)
        #expect(owner.isCurrent(token))
    }

    @Test func reentrantModeResolverCannotOverwriteNewRouteModeOrRequest() throws {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let replacement = article("replacement")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        var newerToken: ReaderPresentationSession.RequestToken?
        var resolvedTargets: [Article] = []

        let advanced = owner.advance(
            .next, lookup: lookup([a, b]),
            browserModeFor: { target in
                resolvedTargets.append(target)
                owner.openBrowser(
                    for: replacement,
                    orderedIDs: ["replacement", "later"],
                    mode: .reader
                )
                newerToken = owner.beginRequest()
                return .original
            }
        )

        let token = try #require(newerToken)
        #expect(!advanced)
        #expect(resolvedTargets == [b])
        #expect(owner.currentArticleID == replacement.id)
        #expect(owner.orderedIDs == ["replacement", "later"])
        #expect(owner.browserMode == .reader)
        #expect(owner.resolvedCurrent(using: { _ in .unavailable }) == replacement)
        #expect(owner.isCurrent(token))
    }

    @Test func reentrantModeResolverClosingReaderCannotBeUndoneByTheOldStep() {
        let owner = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        let token = owner.beginRequest()

        let advanced = owner.advance(
            .next, lookup: lookup([a, b]),
            browserModeFor: { _ in
                owner.closeReader()
                return .reader
            }
        )

        #expect(!advanced)
        #expect(owner.currentArticleID == nil)
        #expect(owner.orderedIDs.isEmpty)
        #expect(owner.browserMode == nil)
        #expect(owner.resolvedCurrent(using: { _ in .found(a) }) == nil)
        #expect(!owner.isCurrent(token))
    }

    @Test func callbacksChangingAnotherOwnerDoNotInvalidateThisOwnersStep() {
        let owner = ReaderPresentationSession()
        let other = ReaderPresentationSession()
        let a = article("a")
        let b = article("b")
        let x = article("x")
        owner.openBrowser(for: a, orderedIDs: ["a", "b"], mode: .original)
        other.open(x, orderedIDs: ["x"])
        let otherToken = other.beginRequest()

        let advanced = owner.advance(
            .next,
            lookup: { id in
                if id == a.id {
                    other.closeReader()
                    return .found(a)
                }
                return id == b.id ? .found(b) : .unavailable
            },
            browserModeFor: { _ in
                other.openBrowser(for: x, orderedIDs: ["x"], mode: .original)
                return .reader
            }
        )

        #expect(advanced)
        #expect(owner.currentArticleID == b.id)
        #expect(owner.orderedIDs == ["a", "b"])
        #expect(owner.browserMode == .reader)
        #expect(other.currentArticleID == x.id)
        #expect(other.orderedIDs == ["x"])
        #expect(other.browserMode == .original)
        #expect(!other.isCurrent(otherToken))
    }

    private func article(
        _ id: Article.ID,
        title: String? = nil,
        publishedAt: TimeInterval = 100
    ) -> Article {
        Article(
            id: id,
            feedID: "feed",
            title: title ?? "Article \(id)",
            summary: "Summary \(id)",
            bodyParagraphs: ["Body \(id)"],
            publishedAt: Date(timeIntervalSince1970: publishedAt),
            url: URL(string: "https://example.invalid/articles/\(id)")!,
            estimatedReadMinutes: 1,
            isRead: false,
            isStarred: false
        )
    }

    private func lookup(_ articles: [Article]) -> (Article.ID) -> ReaderPresentationSession.Lookup {
        let byID = Dictionary(uniqueKeysWithValues: articles.map { ($0.id, $0) })
        return { id in
            guard let article = byID[id] else { return .unavailable }
            return .found(article)
        }
    }
}

@Suite("Nook source menu feed titles")
struct NookSourceMenuTitleTests {
    @Test func uniqueTitlesUseTheFeedNameOrItsCustomTitleVerbatim() {
        let original = feed("first", title: "Daily", url: "https://one.example/rss")
        let renamed = feed("second", title: "Daily", customTitle: "My daily reading", url: "https://two.example/rss")
        let emptyOverride = feed("third", title: "Weekly", customTitle: "", url: "https://three.example/rss")

        let titles = Feed.sourceMenuTitles(for: [original, renamed, emptyOverride])

        #expect(titles == ["first": "Daily", "second": "My daily reading", "third": "Weekly"])
    }

    @Test func equalDisplayTitlesUseOnlyTheFeedHost() {
        let first = feed("private-id-one", title: "Daily",
                         url: "https://account:secret@News.Example:8443/private/rss?token=one#internal")
        let second = feed("private-id-two", title: "From RSS", customTitle: "Daily",
                          url: "https://Other.Example:8444/path?key=two")

        let titles = Feed.sourceMenuTitles(for: [first, second])

        #expect(titles == ["private-id-one": "Daily (news.example)", "private-id-two": "Daily (other.example)"])
    }

    @Test func feedsWithTheSameTitleAndHostAreNumberedInStableIdentityOrder() {
        let first = feed("id-a", title: "Daily", url: "https://news.example/z?token=first")
        let second = feed("id-b", title: "Daily", url: "https://News.Example:8443/a?token=second")
        let other = feed("id-c", title: "Daily", url: "https://other.example/rss")
        let feeds = [second, other, first]

        let titles = Feed.sourceMenuTitles(for: feeds)
        let reorderedTitles = Feed.sourceMenuTitles(for: Array(feeds.reversed()))

        #expect(titles == ["id-a": "Daily (news.example) 1", "id-b": "Daily (news.example) 2",
                           "id-c": "Daily (other.example)"])
        #expect(reorderedTitles == titles)
    }

    @Test func generatedTitlesLeaveCustomTitlesAndHostlessFeedsDistinct() {
        let daily = feed("daily", title: "Daily", url: "https://news.example/rss")
        let other = feed("other", title: "Daily", url: "https://other.example/rss")
        let custom = feed("custom", title: "Custom", customTitle: "Daily (news.example)",
                          url: "https://custom.example/rss")
        let localA = feed("local-a", title: "Saved", url: "file:///private/a.rss")
        let localB = feed("local-b", title: "Saved", url: "file:///private/b.rss")

        let titles = Feed.sourceMenuTitles(for: [daily, other, custom, localB, localA])

        #expect(titles == ["daily": "Daily (news.example) 1", "other": "Daily (other.example)",
                           "custom": "Daily (news.example)", "local-a": "Saved 1", "local-b": "Saved 2"])
    }

    private func feed(_ id: String, title: String, customTitle: String? = nil, url: String) -> Feed {
        Feed(id: id, title: title, siteDescription: "", category: "", systemImage: "newspaper",
             feedURL: URL(string: url)!, siteURL: URL(string: "https://site.example/private")!,
             healthScore: 1, customTitle: customTitle)
    }
}

@Suite("Nook feed and saved URL intake")
@MainActor
struct NookSourceIntakeTests {
    @Test func invalidAddressesLeaveLibraryUntouchedWithoutFetching() async throws {
        let transport = NookSourceFixture { _, _ in .unavailable }
        defer { transport.close() }
        let library = try IsolatedNookLibrary(transport: transport)
        defer { library.close() }

        let host = try #require(transport.url("feed.xml").host)
        for invalid in ["ftp://\(host)/rss", "https://", "https://reader:key@\(host)/article"] {
            await #expect(throws: RSSFeedError.self) {
                try await library.store.addFeed(urlString: invalid)
            }
            await #expect(throws: RSSFeedError.self) {
                _ = try await library.store.saveLink(urlString: invalid)
            }
        }
        #expect(transport.totalRequests == 0)
        #expect(library.store.feeds.isEmpty)
        #expect(library.store.libraryArticles.isEmpty)
        #expect(library.store.selectedFeedIDs.isEmpty)
        #expect(library.store.selectedArticleID == nil)
    }

    @Test func retryAfterHTTPFailureOpensFeedOutsideThePreviousSearch() async throws {
        let transport = NookSourceFixture { url, attempt in
            guard url.path == "/feed.xml", attempt == 2 else { return .unavailable }
            return .rss([("first", "First fixture article"), ("second", "Second fixture article")])
        }
        defer { transport.close() }
        let library = try IsolatedNookLibrary(transport: transport)
        defer { library.close() }
        let store = library.store
        let feedURL = transport.url("feed.xml")
        store.selectSmartSource(.unread)
        try await installUnrelatedSearch(in: store)

        await #expect(throws: RSSFeedError.self) {
            try await store.addFeed(urlString: feedURL.absoluteString)
        }
        #expect(transport.requestCount(for: "/feed.xml") == 1)
        #expect(store.feeds.isEmpty)
        #expect(store.smartSelection == .unread)
        #expect(store.activeSearchQuery == "unrelated fixture query")

        try await store.addFeed(urlString: feedURL.absoluteString)
        #expect(transport.requestCount(for: "/feed.xml") == 2)
        #expect(store.exportableFeeds.map(\.id) == [feedURL.absoluteString])
        #expect(store.selectedFeedIDs == [feedURL.absoluteString])
        #expect(store.smartSelection == nil)
        #expect(store.searchText.isEmpty)
        #expect(store.activeSearchQuery.isEmpty)
        #expect(Set(store.visibleArticles.map(\.title)) == ["First fixture article", "Second fixture article"])
        #expect(store.selectedArticleID == feedURL.absoluteString + "#first")
    }

    @Test func failedFeedAddRestartsTheInterruptedRefresh() async throws {
        let transport = NookSourceFixture { url, attempt in
            guard url.path == "/existing.xml" else { return .unavailable }
            if attempt == 2 {
                try? await Task.sleep(for: .seconds(30))
                return .unavailable
            }
            if attempt == 1 { return .rss([("original", "Original fixture article")]) }
            return .rss([("refreshed", "Article from restarted refresh")])
        }
        defer { transport.close() }
        let library = try IsolatedNookLibrary(transport: transport)
        defer { library.close() }
        let store = library.store
        let existingURL = transport.url("existing.xml")
        try await store.addFeed(urlString: existingURL.absoluteString)

        let refresh = Task { await store.refreshAllAndWait() }
        defer { refresh.cancel() }
        try await waitForFixture { transport.requestCount(for: "/existing.xml") == 2 }
        await #expect(throws: RSSFeedError.self) {
            try await store.addFeed(urlString: transport.url("unavailable.xml").absoluteString)
        }
        await refresh.value

        let restartedArticleID = existingURL.absoluteString + "#refreshed"
        try await waitForFixture { store.article(withID: restartedArticleID) != nil }
        #expect(transport.requestCount(for: "/existing.xml") == 3)
        #expect(transport.requestCount(for: "/unavailable.xml") == 1)
        #expect(store.exportableFeeds.map(\.id) == [existingURL.absoluteString])
        #expect(store.selectedFeedIDs == [existingURL.absoluteString])
        #expect(store.article(withID: restartedArticleID)?.title == "Article from restarted refresh")
    }

    @Test func overlappingSavedURLsKeepOneManagedArticleAndOpenOutsideThePriorSearch() async throws {
        let titleRequests = TitleRequestGate()
        let transport = NookSourceFixture { url, _ in
            guard url.path == "/article.html" else { return .unavailable }
            await titleRequests.waitForTwoRequests()
            return .html("<html><head><title>Saved fixture &amp; title</title></head></html>")
        }
        defer { transport.close() }
        let library = try IsolatedNookLibrary(transport: transport)
        defer { library.close() }
        let store = library.store
        let articleURL = transport.url("article.html")
        store.selectSmartSource(.unread)
        try await installUnrelatedSearch(in: store)

        async let first = store.saveLink(urlString: articleURL.absoluteString)
        async let second = store.saveLink(urlString: articleURL.absoluteString)
        let ids = try await [first, second]
        let savedID = ReaderStore.savedLinksFeedID + "#" + articleURL.absoluteString
        #expect(ids == [savedID, savedID])
        #expect(transport.requestCount(for: "/article.html") == 2)
        #expect(store.feeds.map(\.id) == [ReaderStore.savedLinksFeedID])
        #expect(store.exportableFeeds.isEmpty)
        #expect(store.libraryArticles.map(\.id) == [savedID])
        #expect(store.article(withID: savedID)?.title == "Saved fixture & title")

        let repeatID = try await store.saveLink(urlString: "  \(articleURL.absoluteString)\n")
        #expect(repeatID == savedID)
        #expect(transport.requestCount(for: "/article.html") == 2)

        store.openArticle(id: repeatID)
        #expect(store.selectedArticleID == savedID)
        #expect(store.visibleArticles.map(\.id) == [savedID])
        #expect(store.smartSelection == .all)
        #expect(store.activeSearchQuery.isEmpty)
    }

    private func installUnrelatedSearch(in store: ReaderStore) async throws {
        store.searchText = "unrelated fixture query"
        store.debounceSearch()
        try await waitForFixture { store.activeSearchQuery == "unrelated fixture query" }
    }

    private func waitForFixture(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition(), "The expected store or transport event must complete")
    }
}

@MainActor
private final class IsolatedNookLibrary {
    let store: ReaderStore
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let defaultsName = "NookSourceIntakeTests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    init(transport: NookSourceFixture) throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = ReaderStore._makeForTesting(
            storage: ReaderStorage(directoryURL: directory), historyDefaults: defaults,
            feedService: RSSFeedService(session: transport.session))
    }

    func close() {
        defaults.removePersistentDomain(forName: defaultsName)
        try? FileManager.default.removeItem(at: directory)
    }
}

private actor TitleRequestGate {
    private var arrivals = 0

    func waitForTwoRequests() async {
        arrivals += 1
        let deadline = ContinuousClock.now + .seconds(5)
        while arrivals < 2, !Task.isCancelled, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

private final class NookSourceFixture: Sendable {
    struct Response: Sendable {
        let status: Int
        let type: String
        let body: String

        static let unavailable = Response(status: 503, type: "text/plain", body: "Fixture temporarily unavailable")

        static func html(_ body: String) -> Self {
            Response(status: 200, type: "text/html", body: body)
        }

        static func rss(_ articles: [(guid: String, title: String)]) -> Self {
            let date = Date.now
            let items = articles.enumerated().map { index, article in
                let publishedAt = date.addingTimeInterval(-Double(index) * 3_600)
                    .formatted(.iso8601)
                return """
                <item><title>\(article.title)</title><guid isPermaLink="false">\(article.guid)</guid>
                <link>https://localhost/\(article.guid)</link><pubDate>\(publishedAt)</pubDate>
                <description>\(article.title) body</description></item>
                """
            }.joined()
            return Response(status: 200, type: "application/rss+xml", body: """
                <rss version="2.0"><channel><title>Nook test feed</title>
                <link>https://localhost</link><description>Nook fixture feed</description>
                \(items)</channel></rss>
                """)
        }
    }

    typealias Handler = @Sendable (URL, Int) async -> Response
    private let host = "nook-\(UUID().uuidString.lowercased()).invalid"
    private let counts = Mutex<[String: Int]>([:])
    private let handler: Handler
    let session: URLSession

    init(handler: @escaping Handler) {
        self.handler = handler
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [NookSourceFixtureProtocol.self]
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
        NookSourceFixtureProtocol.fixtures.withLock { $0[host] = self }
    }

    func url(_ file: String) -> URL {
        URL(string: "https://\(host)/\(file)")!
    }

    var totalRequests: Int {
        counts.withLock { $0.values.reduce(0, +) }
    }

    func requestCount(for path: String) -> Int {
        counts.withLock { $0[path, default: 0] }
    }

    func response(for url: URL) async -> Response {
        let attempt = counts.withLock { counts in
            counts[url.path, default: 0] += 1
            return counts[url.path, default: 0]
        }
        return await handler(url, attempt)
    }

    func close() {
        session.invalidateAndCancel()
        NookSourceFixtureProtocol.fixtures.withLock { $0[host] = nil }
    }
}

private final class NookSourceFixtureProtocol: URLProtocol, @unchecked Sendable {
    static let fixtures = Mutex<[String: NookSourceFixture]>([:])
    private let responseTask = Mutex<Task<Void, Never>?>(nil)

    // Route every request from this session through the fixture, so missing
    // responses cannot leak to DNS or an external server.
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host,
              let fixture = Self.fixtures.withLock({ $0[host] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        responseTask.withLock { task in
            task = Task { @Sendable [self, fixture, url] in
                let reply = await fixture.response(for: url)
                guard !Task.isCancelled,
                      let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1",
                          headerFields: ["Content-Type": reply.type]) else { return }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }
    }

    override func stopLoading() {
        responseTask.withLock { task in
            task?.cancel()
            task = nil
        }
    }
}

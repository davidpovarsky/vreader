import Foundation
import Testing
@testable import vreader

@Suite("Reader transitions during PDF geometry preparation")
struct ReadrPDFInteractionStateTests {
    typealias State = ReadrPDFInteractionState

    @Test func turnDuringActivationUsesCanonicalPageIncludingWhenAnOldSourceRemains() {
        #expect(State.turn(activePage: nil, currentPage: 4, count: 7, forward: true, local: false) == .activate(5))
        #expect(State.turn(activePage: nil, currentPage: 4, count: 7, forward: false, local: true) == .activate(3))
        #expect(State.turn(activePage: nil, currentPage: 0, count: 7, forward: false, local: false) == .ignore)
        #expect(State.turn(activePage: nil, currentPage: 6, count: 7, forward: true, local: false) == .ignore)
    }

    @Test func activeTurnsStayOnTheSpreadOrPrepareTheAdjacentPhysicalPage() {
        #expect(State.turn(activePage: 3, currentPage: 2, count: 4, forward: true, local: true) == .local)
        #expect(State.turn(activePage: 3, currentPage: 2, count: 4, forward: false, local: false) == .prepare(2))
        #expect(State.turn(activePage: 3, currentPage: 2, count: 4, forward: true, local: false) == .ignore)
    }

    @Test func dismissalRevokesOnlyThePendingReflowSelectionAndPostingIsOneShot() {
        let first = UUID(), second = UUID()
        var menu = State.Menu()
        menu.pending = first
        let dismissed = menu.take(first)
        #expect(dismissed)
        let stalePost = menu.take(first)
        #expect(!stalePost)
        menu.pending = second
        let staleDismissal = menu.take(first)
        #expect(!staleDismissal)
        let current = menu.take(second)
        #expect(current)
        let duplicate = menu.take(second)
        #expect(!duplicate)
    }

    @Test func correctedTextIsKeptByRangeAndNotByObject() {
        let captured = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        let sameRange = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        let movedHandle = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 5)])
        let otherPage = State.NativeSelection(page: 2, ranges: [NSRange(location: 4, length: 3)])
        #expect(State.keepsMapping(captured: captured, current: sameRange))
        #expect(!State.keepsMapping(captured: captured, current: movedHandle))
        #expect(!State.keepsMapping(captured: captured, current: otherPage))
        #expect(!State.keepsMapping(captured: captured, current: nil))
        #expect(!State.keepsMapping(captured: nil, current: nil))
        let empty = State.NativeSelection(page: 1, ranges: [])
        #expect(!State.keepsMapping(captured: empty, current: empty))
    }

    @Test func changingTheRangeDuringPreparationReplaysTheLatestNativeSelection() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        let b = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 6)])
        var drag = State.NativeDrag()
        drag.pending = a
        #expect(!drag.shouldForward(a))
        #expect(drag.shouldForward(b))
        #expect(drag.shouldForward(nil))
        let otherPage = State.NativeSelection(page: 2, ranges: a.ranges)
        #expect(drag.shouldForward(otherPage))
        #expect(!drag.canPublish(b))
        #expect(drag.canPublish(a))
    }

    @Test func aRangeReportedAfterTheFingerLiftsIsStillCorrected() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        let b = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 6)])
        let c = State.NativeSelection(page: 1, ranges: [NSRange(location: 2, length: 8)])
        var drag = State.NativeDrag()
        #expect(drag.change(to: a, at: 100) == .forward)
        let opened1 = drag.release(at: 100, began: 99, changed: false)
        #expect(opened1)
        #expect(drag.change(to: a, at: 103.4) == .correct)
        drag.pending = a
        #expect(drag.change(to: a, at: 100.1) == .wait)
        #expect(drag.change(to: b, at: 100.1) == .correct)
        #expect(drag.change(to: b, at: 130) == .forward)
        drag.publish(c)
        #expect(drag.change(to: c, at: 100.3) == .forward)
        #expect(drag.change(to: b, at: 103.4) == .correct)
        drag.publish(c)
        drag.publish(c)
        #expect(drag.change(to: b, at: 103.5) == .forward)
        let opened2 = drag.release(at: 104, began: 103, changed: true)
        #expect(opened2)
        #expect(drag.change(to: b, at: 104.1) == .correct)
        drag.finish()
        #expect(drag.change(to: b, at: 104.1) == .forward)
        let opened3 = drag.release(at: 104, began: 103, changed: true)
        #expect(opened3)
        drag.hidden = true
        drag.hidden = false
        #expect(drag.change(to: b, at: 104.1) == .forward)
    }

    @Test func clearingTheSelectionEndsTheLiftedDrag() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 0, length: 4)])
        let b = State.NativeSelection(page: 1, ranges: [NSRange(location: 10, length: 4)])
        var drag = State.NativeDrag()
        let opened = drag.release(at: 100, began: 99, changed: true)
        #expect(opened)
        drag.publish(a)
        #expect(drag.change(to: nil, at: 101) == .end)
        drag.finish()
        #expect(drag.change(to: b, at: 101.5) == .forward)
    }

    @Test func returningToThePublishedRangeKeepsLaterCorrectionsOpen() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 0, length: 4)])
        let b = State.NativeSelection(page: 1, ranges: [NSRange(location: 10, length: 4)])
        var drag = State.NativeDrag()
        let opened = drag.release(at: 100, began: 99, changed: true)
        #expect(opened)
        drag.publish(a)
        #expect(drag.change(to: b, at: 101) == .correct)
        drag.pending = b
        #expect(drag.change(to: a, at: 101.1) == .forward)
        drag.pending = nil
        #expect(drag.change(to: b, at: 101.2) == .correct)
    }

    @Test func correctedTextNeedsTheSameCharactersBack() {
        let text = "one two\nthree"
        let asked = State.NativeSelection(page: 1, ranges: [NSRange(location: 0, length: 3), NSRange(location: 4, length: 3)])
        let joined = State.NativeSelection(page: 1, ranges: [NSRange(location: 0, length: 8)])
        let wider = State.NativeSelection(page: 1, ranges: [NSRange(location: 0, length: 10)])
        let otherPage = State.NativeSelection(page: 2, ranges: asked.ranges)
        #expect(State.sameText(asked, joined, in: text))
        #expect(!State.sameText(asked, wider, in: text))
        #expect(!State.sameText(asked, otherPage, in: text))
        #expect(!State.sameText(asked, nil, in: text))
    }

    @Test func aSwipeThatChangedNothingDoesNotWaitForASelection() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        var drag = State.NativeDrag()
        let opened4 = drag.release(at: 100, began: 99.9, changed: false)
        #expect(!opened4)
        #expect(drag.change(to: a, at: 100.1) == .forward)
        let opened5 = drag.release(at: 100, began: 99.9, changed: true)
        #expect(opened5)
        #expect(drag.change(to: a, at: 100.1) == .correct)
    }

    @Test func readingModeDiscardsPendingDragEvenIfOriginalPagesReturnsBeforeCompletion() {
        let a = State.NativeSelection(page: 1, ranges: [NSRange(location: 4, length: 3)])
        var drag = State.NativeDrag()
        drag.pending = a
        drag.hidden = true
        #expect(drag.pending == nil)
        #expect(!drag.shouldForward(a))
        #expect(!drag.canPublish(a))
        drag.hidden = false
        #expect(drag.shouldForward(a))
        #expect(!drag.canPublish(a))
    }
}

extension ReadrPDFInteractionStateTests {
    @Test func restoringAnotherPageKeepsThePendingResumeUntilActivation() {
        var resume = State.Resume()
        resume.request(true)
        resume.request(false)
        #expect(resume.pending)
        resume.clear()
        resume.request(false)
        #expect(!resume.pending)
    }
}

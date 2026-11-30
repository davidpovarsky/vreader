#if canImport(UIKit)
import Foundation
import Testing
@testable import vreader

@Suite("Readr note presentation isolates async saves") @MainActor
struct ReadrNoteDraftPresentationTests {
    @Test func saveInFlightRejectsAnotherSubmitAndInteractiveCancel() async {
        let h = ReadrNoteHarness()
        let session = h.session()
        let presenter = ReadrNoteDraftPresenter()
        presenter.present(session)
        await h.annotations.holdNextAdd()
        let pending = Task { await presenter.save(id: session.id) }
        await pollUntil { await h.annotations.isHeld }
        let held = await h.annotations.isHeld
        #expect(held && session.isSaving)
        let duplicate = await presenter.save(id: session.id)
        let cancelled = presenter.cancel(id: session.id)
        #expect(!duplicate && !cancelled)
        #expect(presenter.presented?.id == session.id)
        await h.annotations.release()
        let result = await pending.value
        #expect(result)
        #expect(await h.annotations.addCount == 1)
        #expect(presenter.presented == nil)
    }

    @Test(arguments: [false, true])
    func cancelKeepsPreviouslyCommittedRowsButCannotResumeTheDiscardedEditor(partial: Bool) async throws {
        let h = ReadrNoteHarness()
        let session = h.session()
        let presenter = ReadrNoteDraftPresenter()
        presenter.present(session)
        if partial {
            await h.highlights.setAddFailure(true)
            _ = await presenter.save(id: session.id)
            #expect(session.annotationID != nil)
        }
        let cancelled = presenter.cancel(id: session.id)
        #expect(cancelled)
        presenter.didDismiss()
        #expect(presenter.presented == nil)
        let retry = await session.save()
        #expect(!retry)
        let records = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        #expect(records.count == (partial ? 1 : 0))
        #expect(await h.annotations.addCount == (partial ? 1 : 0))
        #expect(h.renderer.applied.isEmpty)
    }

    @Test(arguments: [false, true])
    func outgoingSaveCannotDismissClearOrPaintOverNewerNote(fails: Bool) async throws {
        let h = ReadrNoteHarness()
        let first = h.session(offset: 10, draft: "First draft")
        let second = h.session(offset: 100, draft: "Newer draft")
        let presenter = ReadrNoteDraftPresenter()
        presenter.present(first)
        await h.annotations.holdNextAdd()
        let pending = Task { await presenter.save(id: first.id) }
        await pollUntil { await h.annotations.isHeld }
        let held = await h.annotations.isHeld
        #expect(held)
        presenter.present(second)
        #expect(presenter.presented == nil, "Replacement waits for real native dismissal")
        presenter.didDismiss()
        #expect(presenter.presented?.id == second.id)
        await h.annotations.setAddFailure(fails)
        await h.annotations.release()
        let oldResult = await pending.value
        #expect(!oldResult)
        #expect(presenter.presented?.id == second.id)
        #expect(second.draft == "Newer draft" && second.errorMessage == nil)
        #expect(!second.isSaving && !second.didSave)
        #expect(h.renderer.applied.isEmpty && h.renderer.metadataRefreshes == 0)
        let notes = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        let highlights = try await h.highlights.fetchHighlights(forBookWithKey: h.key)
        #expect(notes.count == (fails ? 0 : 1))
        #expect(highlights.count == (fails ? 0 : 1))
        if !fails { #expect(notes.first?.locator.charRangeStartUTF16 == 10) }
        let staleCancel = presenter.cancel(id: first.id)
        #expect(!staleCancel && presenter.presented?.id == second.id)
    }

    @Test(arguments: [false, true])
    func replacementAfterCommittedAnnotationCannotPaintOrRefreshNewEditor(existingHighlight: Bool) async throws {
        let h = ReadrNoteHarness()
        let first = h.session(draft: "Saved before replacement")
        if existingHighlight {
            _ = try await h.highlights.addHighlight(locator: first.locator, selectedText: first.selectedText,
                color: "green", note: "Previous note", toBookWithKey: h.key)
            await h.highlights.holdNextUpdate()
        } else {
            await h.highlights.holdNextAdd()
        }
        let presenter = ReadrNoteDraftPresenter()
        presenter.present(first)
        let pending = Task { await presenter.save(id: first.id) }
        await pollUntil { await h.highlights.isHeld }
        let held = await h.highlights.isHeld
        #expect(held)
        let committed = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        #expect(committed.count == 1)
        let paintsBeforeReplacement = h.renderer.applied.count
        let second = h.session(offset: 100, draft: "Second editor")
        presenter.present(second)
        presenter.didDismiss()
        await h.highlights.release()
        let oldResult = await pending.value
        #expect(!oldResult)
        #expect(presenter.presented?.id == second.id)
        #expect(second.draft == "Second editor" && second.errorMessage == nil)
        #expect(h.renderer.applied.count == paintsBeforeReplacement)
        #expect(h.renderer.metadataRefreshes == 0)
        let retained = try await h.annotations.fetchAnnotations(forBookWithKey: h.key)
        let marks = try await h.highlights.fetchHighlights(forBookWithKey: h.key)
        #expect(retained.count == 1 && retained.first?.annotationId == committed.first?.annotationId)
        #expect(marks.count == 1 && marks.first?.note == "Saved before replacement")
    }

    @Test func readerDepartureDropsQueuedEditorAndDisablesLateActions() async {
        let h = ReadrNoteHarness()
        let first = h.session(), second = h.session(offset: 100)
        let presenter = ReadrNoteDraftPresenter()
        presenter.present(first)
        presenter.present(second)
        presenter.invalidateAll()
        presenter.didDismiss()
        #expect(presenter.presented == nil)
        let oldSave = await presenter.save(id: first.id)
        let queuedSave = await presenter.save(id: second.id)
        let discardedSessionSave = await second.save()
        #expect(!oldSave && !queuedSave && !discardedSessionSave)
        #expect(await h.annotations.addCount == 0)
    }
}
#endif

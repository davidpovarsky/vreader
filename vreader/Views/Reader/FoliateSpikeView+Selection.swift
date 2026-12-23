// AZW3/MOBI uses the same Readr selection menu as the native readers. The
// native CFI is cached under a once-only token; the menu never makes a locator.
#if canImport(UIKit)
import SwiftUI
import SwiftData

private struct FoliateSelectionHandlerModifier: ViewModifier {
    let fingerprintKey: String?
    let theme: ReaderThemeV2
    let readerToken: UUID?
    let clearNativeSelection: () -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var session = ReadrFoliateSelectionSession()
    @State private var noteSheets = ReadrNativeSheetLifecycle<ReadrFoliateNotePresentation>()
    @State private var saveFailed = false
    @State private var saveState = ReadrFoliateSaveState()

    func body(content: Content) -> some View {
        content
            .selectionPopoverPresenter(theme: theme, readerToken: readerToken, onActionDismiss: { action, token in
                // Not `session.clear()`: it dropped the passage before the colour was saved,
                // so the highlight was lost without a message.
                session.didDispatch(action, token: token)
                clearNativeSelection()
            }, onDismiss: {
                session.clear()
                clearNativeSelection()
            })
            .onReceive(NotificationCenter.default.publisher(for: .foliateSelectionDetected)) { note in
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken), noteSheets.active == nil,
                      let selection = ReadrFoliateSelection(userInfo: note.userInfo,
                        bookKey: fingerprintKey) else { return }
                saveState.cancel()
                saveFailed = false
                let token = session.store(selection)
                SelectionPopoverRequest.postTokenBacked(text: selection.text, requestToken: token,
                    readerToken: readerToken)
            }
            .onReceive(NotificationCenter.default.publisher(for: .foliateSelectionCleared)) { note in
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken),
                      let key = note.userInfo?["fingerprintKey"] as? String,
                      key == fingerprintKey else { return }
                invalidateSelection()
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerHighlightRequested)) { note in
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken),
                      let selection = session.consume(
                    token: note.userInfo?["selectionRequestToken"] as? UUID) else { return }
                let color = NamedHighlightColor(rawValue: resolveHighlightColor(from: note)) ?? .yellow
                save(ReadrFoliateSaveRequest(selection: selection, color: color, note: nil))
            }
            .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) { note in
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken),
                      let selection = session.consume(
                    token: note.userInfo?["selectionRequestToken"] as? UUID) else { return }
                noteSheets.present(ReadrFoliateNotePresentation(selection: selection,
                    color: .yellow, draft: "", retryRequestID: nil))
            }
            .sheet(item: noteBinding, onDismiss: noteDidDismiss) { presentation in
                ReadrFoliateNoteSheet(presentation: presentation,
                    onSave: { draft in
                        guard noteSheets.active?.id == presentation.id else { return }
                        save(ReadrFoliateSaveRequest(selection: presentation.selection,
                            color: presentation.color, note: draft))
                        noteSheets.dismiss(id: presentation.id)
                    },
                    onCancel: { noteSheets.dismiss(id: presentation.id) })
            }
            .alert("Couldn’t save highlight", isPresented: $saveFailed) {
                Button("Retry") { retrySave() }
                Button("Cancel", role: .cancel) { saveState.cancel() }
            } message: {
                Text("Your selected passage and note are kept for another attempt.")
            }
            .onDisappear {
                invalidateSelection(); noteSheets.cancelAll()
                saveState.cancel(); saveFailed = false
            }
    }

    private var noteBinding: Binding<ReadrFoliateNotePresentation?> {
        Binding(get: { noteSheets.item }, set: { if $0 == nil { noteSheets.beginInteractiveDismissal() } })
    }

    private func invalidateSelection() {
        guard let token = session.token else { return }
        session.clear()
        SelectionPopoverRequest.dismiss(requestToken: token)
    }

    private func noteDidDismiss() {
        let outgoing = noteSheets.didDismiss()
        // A retry editor cancelled without saving still owns its old request.
        // A save has already captured a NEW request, which this cannot clear.
        if let retryID = outgoing?.retryRequestID, saveState.request?.id == retryID {
            saveState.cancel()
        }
        if noteSheets.active == nil, saveState.failed { saveFailed = true }
    }

    private func retrySave() {
        guard let request = saveState.request else { return }
        if let note = request.note {
            noteSheets.present(ReadrFoliateNotePresentation(selection: request.selection,
                color: request.color, draft: note, retryRequestID: request.id))
        } else {
            save(request)
        }
    }

    private func save(_ request: ReadrFoliateSaveRequest) {
        saveState.begin(request)
        let persistence = PersistenceActor(modelContainer: modelContext.container)
        Task { @MainActor in
            do {
                try await session.save(request.selection, color: request.color,
                    note: request.note, persistence: persistence)
                guard saveState.finish(id: request.id, succeeded: true) else { return }
                HapticFeedbackProvider().triggerLightImpact()
            } catch {
                guard saveState.finish(id: request.id, succeeded: false) else { return }
                // Never present an error/Retry editor over a sheet that has
                // not finished its native dismissal yet.
                if noteSheets.active == nil { saveFailed = true }
            }
        }
    }
}

extension View {
    func foliateSelectionHandler(
        fingerprintKey: String?, theme: ReaderThemeV2 = .paper,
        readerToken: UUID? = nil,
        clearNativeSelection: @escaping () -> Void = {}
    ) -> some View {
        modifier(FoliateSelectionHandlerModifier(fingerprintKey: fingerprintKey, theme: theme,
            readerToken: readerToken, clearNativeSelection: clearNativeSelection))
    }
}
#endif

#if canImport(UIKit)
import SwiftUI

/// A newer note waits for the outgoing native sheet's actual dismissal. Every
/// button and asynchronous completion retains its own immutable session UUID.
@Observable @MainActor
final class ReadrNoteDraftPresenter {
    private var lifecycle = ReadrNativeSheetLifecycle<ReadrNoteDraftSession>()
    private var latestRequested: ReadrNoteDraftSession?
    var presented: ReadrNoteDraftSession? { lifecycle.item }

    func present(_ session: ReadrNoteDraftSession) {
        if latestRequested?.id != session.id { latestRequested?.invalidate() }
        if lifecycle.active?.id != session.id { lifecycle.active?.invalidate() }
        latestRequested = session
        lifecycle.present(session)
    }

    @discardableResult
    func save(id: UUID) async -> Bool {
        guard let session = presented, session.id == id else { return false }
        guard await session.save(), presented?.id == id else { return false }
        session.invalidate()
        lifecycle.dismiss(id: id)
        return true
    }

    @discardableResult
    func cancel(id: UUID) -> Bool {
        guard let session = presented, session.id == id, !session.isSaving else { return false }
        session.invalidate()
        lifecycle.dismiss(id: id)
        return true
    }

    func interactiveDismissal() {
        guard let session = presented else { return }
        cancel(id: session.id)
    }

    func didDismiss() {
        lifecycle.didDismiss()?.invalidate()
        if lifecycle.active == nil { latestRequested = nil }
    }

    func invalidateAll() {
        latestRequested?.invalidate()
        latestRequested = nil
        lifecycle.active?.invalidate()
        lifecycle.cancelAll()
    }
}

struct ReadrNoteDraftSheet: ViewModifier {
    let presenter: ReadrNoteDraftPresenter
    let bookFingerprintKey: String
    let readerToken: UUID?

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(
                get: { presenter.presented },
                set: { if $0 == nil { presenter.interactiveDismissal() } }
            ), onDismiss: { presenter.didDismiss() }) { session in
                @Bindable var session = session
                AddNoteSheet(selectedText: session.selectedText, noteText: $session.draft,
                    onSave: { Task { await presenter.save(id: session.id) } },
                    onCancel: { presenter.cancel(id: session.id) },
                    isSaving: session.isSaving, errorMessage: session.errorMessage, dismissAfterActions: false)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .onChange(of: bookFingerprintKey) { _, _ in presenter.invalidateAll() }
            .onChange(of: readerToken) { _, _ in presenter.invalidateAll() }
            .onDisappear { presenter.invalidateAll() }
    }
}
#endif

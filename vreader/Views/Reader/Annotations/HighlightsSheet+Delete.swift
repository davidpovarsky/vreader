// Purpose: Bug #249 / GH #1080 — `HighlightsSheet`'s delete + copy actions
// and the per-row interaction handlers for the committed delete affordance
// (`dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`).
//
// Split out of `HighlightsSheet.swift` to keep the main view file under the
// ~300-line guideline (`.claude/rules/50-codebase-conventions.md` §9) — the
// same `+Export` / `+Support` cross-file pattern.
//
// The delete routes through the already-loaded `HighlightListViewModel.
// removeHighlight` / `AnnotationListViewModel.removeAnnotation` (the data
// path the feature #62 WI-5 migration left intact); Copy mirrors the
// in-reader popover's `.copy` semantics (`HighlightPopoverActionRouter` —
// `UIPasteboard.general.string`). Edit is a navigate-to-passage handoff (the
// sheet does not embed an editor — the design hands editing off to the
// existing `HighlightActionCard` / note editor).
//
// @coordinates-with: HighlightsSheet.swift, NotesRowState.swift,
//   NotesActionMenu.swift, HighlightListViewModel.swift,
//   AnnotationListViewModel.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// One highlight or note in a list, with its menu, its swipe actions and its delete question.
struct AnnotationListRow: View {
    let item: AnnotationStreamItem
    let theme: ReaderThemeV2
    let metaLabel: String
    let menuLabel: String
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onCopy: () -> Void
    let onDelete: () async -> Bool

    @State private var asksToDelete = false
    @State private var isDeleting = false
    @State private var deleteFailed = false

    private var isNote: Bool { if case .standalone = item { true } else { false } }

    /// The list's sections name the chapter or the book, so a row says only the page.
    static func pageLabel(for locator: Locator) -> String {
        locator.page.map { String(localized: "p. \($0 + 1)") } ?? ""
    }

    var body: some View {
        card
            .swipeActions(edge: .trailing) {
                // Not the destructive role: it takes the row away before the question is answered.
                Button { asksToDelete = true } label: { Label("Delete", systemImage: "trash") }
                    .tint(.red)
                Button(action: onEdit) { Label("Edit", systemImage: "pencil") }
                    .tint(.gray)
            }
            .alert(isNote ? "Delete this note?" : "Delete this highlight?", isPresented: $asksToDelete) {
                Button("Delete", role: .destructive) { delete() }
                    .accessibilityIdentifier("notesDeleteConfirm")
                Button("Cancel", role: .cancel) {}
                    .accessibilityIdentifier("notesDeleteCancel")
            } message: {
                Text(isNote ? "The note comes off the chapter. Can't be undone."
                     : "The color, the note, and the underline come off the page. Can't be undone.")
            }
    }

    @ViewBuilder private var card: some View {
        switch item {
        case .highlight(let record):
            HighlightCardV3(theme: theme, highlight: record, metaLabel: metaLabel, onJump: { _ in onOpen() },
                usesBodyOverride: deleteFailed, jumpEnabled: !isDeleting,
                metaTrailing: { accessory }, bodyOverride: { failure })
                .accessibilityIdentifier("highlightCard-\(record.highlightId)")
        case .standalone(let record):
            StandaloneNoteCard(theme: theme, note: record, metaLabel: metaLabel, onJump: { _ in onOpen() },
                usesBodyOverride: deleteFailed, jumpEnabled: !isDeleting,
                metaTrailing: { accessory }, bodyOverride: { failure })
                .accessibilityIdentifier("standaloneNoteCard-\(record.annotationId)")
        }
    }

    @ViewBuilder private var accessory: some View {
        if isDeleting {
            ProgressView().accessibilityLabel("Deleting…")
        } else if !deleteFailed {
            Menu {
                Button(action: onEdit) {
                    Label(isNote ? "Edit note" : "Edit note…", systemImage: "pencil")
                }
                .accessibilityIdentifier("notesActionEdit")
                Button(action: onCopy) {
                    Label(isNote ? "Copy note" : "Copy quote", systemImage: "doc.on.doc")
                }
                .accessibilityIdentifier("notesActionCopy")
                Button(role: .destructive) { asksToDelete = true } label: {
                    Label(isNote ? "Delete note" : "Delete highlight", systemImage: "trash")
                }
                .accessibilityIdentifier("notesActionDelete")
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(menuLabel)
            .accessibilityIdentifier("notesRowMoreButton")
        }
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isNote ? "Couldn't delete the note. Tap retry." : "Couldn't delete. Tap retry.")
                .font(.subheadline)
                .foregroundStyle(ReadrPalette(theme: theme).danger)
            HStack(spacing: 12) {
                Button("Retry") { delete() }
                    .accessibilityIdentifier("notesRowErrorRetry")
                Button("Cancel") { deleteFailed = false }
                    .accessibilityIdentifier("notesRowErrorUndo")
            }
            .buttonStyle(.bordered)
        }
    }

    private func delete() {
        isDeleting = true
        deleteFailed = false
        Task {
            deleteFailed = !(await onDelete())
            isDeleting = false
        }
    }
}

extension HighlightsSheet {

    // MARK: - Per-row handlers (the design's `handlers(id)` closures)

    /// Copy the row's text to the pasteboard (the menu's Copy item). A
    /// highlight copies its quoted passage; a standalone note copies its
    /// body — mirroring the in-reader popover's `.copy`.
    func copy(_ item: AnnotationStreamItem) {
        switch item {
        case .highlight(let record):
            UIPasteboard.general.string = record.selectedText
        case .standalone(let record):
            UIPasteboard.general.string = record.content
        }
    }

    /// Edit handoff — navigate to the passage and dismiss the sheet so the
    /// user lands where the in-reader edit affordance (the highlight popover
    /// for highlights, the note editor for standalones) is reachable. The
    /// sheet itself does not embed an editor (the design's "handoff, not
    /// re-implementation"). Auto-opening the editor after the jump is tracked
    /// as a follow-up (the in-reader popover only opens on a real
    /// `.readerHighlightTapped`, which has no programmatic post-navigation
    /// entry point yet).
    func edit(_ item: AnnotationStreamItem) {
        if let onEdit {
            onEdit(item)
            return
        }
        // Navigate to the passage (the #1080 handoff) …
        switch item {
        case .highlight(let record):  navigateHighlight(record)
        case .standalone(let record): onNavigate(record.locator)
        }
        onDismiss()
        // … then Feature #1121 WI-2: request the in-reader editor to auto-open.
        // For a highlight we post `.readerHighlightEditRequested`; the mounted
        // `HighlightPopoverModifier` resolves the record (book-scoped) and opens
        // the unified card in editing mode. A standalone-note editor path is WI-3
        // (still navigate-only). The book key + a single-flight token scope/order
        // the request (HighlightEditHandoff + the VM's latest-token supersession).
        switch HighlightEditHandoff.action(
            for: item, bookFingerprintKey: bookFingerprintKey, token: UUID()
        ) {
        case .requestHighlightEdit(let request):
            NotificationCenter.default.post(
                name: .readerHighlightEditRequested, object: request,
                userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken)
            )
        case .openStandaloneNote:
            break // WI-3
        }
    }

    // MARK: - Delete plumbing

    /// Runs the actual remove through the loaded view model. Returns whether
    /// the VM reports success (its `errorMessage` stays nil). The VMs remove
    /// the record from both `PersistenceActor` storage and their in-memory
    /// array, and post the reader-sync notifications (`.readerHighlightRemoved`
    /// + the Foliate JS-strip for `.epub`-anchored highlights).
    func performDelete(_ item: AnnotationStreamItem) async -> Bool {
        switch item {
        case .highlight(let record):
            guard let vm = highlightVM else { return false }
            await vm.removeHighlight(highlightId: record.highlightId)
            return vm.errorMessage == nil
        case .standalone(let record):
            guard let vm = annotationVM else { return false }
            await vm.removeAnnotation(annotationId: record.annotationId)
            return vm.errorMessage == nil
        }
    }

    /// VoiceOver label for the ⋯ button — names the row's kind + chapter.
    func moreButtonLabel(for item: AnnotationStreamItem) -> String {
        switch item {
        case .highlight(let r):
            let chapter = chapterTitle(for: r.locator) ?? String(localized: "this position")
            return String(localized: "Actions for highlight on \(chapter)")
        case .standalone(let r):
            let chapter = chapterTitle(for: r.locator) ?? String(localized: "this position")
            return String(localized: "Actions for note on \(chapter)")
        }
    }
}

// MARK: - Testing hooks

#if DEBUG
extension HighlightsSheet {

    /// Loads the view models, deletes the highlight through the real
    /// `removeHighlight` path, and returns the resulting stream (newest-first
    /// All filter) — for the bug-249 delete-effect test. Mirrors the
    /// `loadStreamForTesting` hook: returns the value rather than mutating
    /// `@State` (which is not observable outside a render tree).
    func deleteHighlightForTesting(highlightId: UUID) async -> [AnnotationStreamItem] {
        let (hVM, aVM) = await loadVMsForTesting()
        await hVM.removeHighlight(highlightId: highlightId)
        return AnnotationStreamBuilder.stream(
            highlights: hVM.highlights, annotations: aVM.annotations, filter: .all
        )
    }

    /// As `deleteHighlightForTesting`, for a standalone annotation.
    func deleteAnnotationForTesting(annotationId: UUID) async -> [AnnotationStreamItem] {
        let (hVM, aVM) = await loadVMsForTesting()
        await aVM.removeAnnotation(annotationId: annotationId)
        return AnnotationStreamBuilder.stream(
            highlights: hVM.highlights, annotations: aVM.annotations, filter: .all
        )
    }

    /// Loads the VMs, copies the highlight's quote to the pasteboard.
    func copyHighlightForTesting(highlightId: UUID) async {
        let (hVM, _) = await loadVMsForTesting()
        guard let record = hVM.highlights.first(where: { $0.highlightId == highlightId }) else { return }
        copy(.highlight(record))
    }

    /// Loads the VMs, copies the standalone note's body to the pasteboard.
    func copyAnnotationForTesting(annotationId: UUID) async {
        let (_, aVM) = await loadVMsForTesting()
        guard let record = aVM.annotations.first(where: { $0.annotationId == annotationId }) else { return }
        copy(.standalone(record))
    }

    /// Builds + loads a fresh pair of VMs over the sheet's container — the
    /// shared setup for the delete/copy hooks.
    private func loadVMsForTesting() async -> (HighlightListViewModel, AnnotationListViewModel) {
        let persistence = PersistenceActor(modelContainer: modelContainer)
        let hVM = HighlightListViewModel(
            bookFingerprintKey: bookFingerprintKey,
            store: persistence, totalTextLengthUTF16: nil
        )
        let aVM = AnnotationListViewModel(
            bookFingerprintKey: bookFingerprintKey, store: persistence
        )
        await hVM.loadHighlights()
        await aVM.loadAnnotations()
        return (hVM, aVM)
    }
}
#endif
#endif

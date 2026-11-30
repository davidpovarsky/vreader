#if canImport(UIKit)
import SwiftUI

struct ReadrFoliateNotePresentation: Identifiable {
    let id = UUID()
    let selection: ReadrFoliateSelection
    let color: NamedHighlightColor
    let draft: String
    let retryRequestID: UUID?
}

/// The draft belongs to this native sheet instance, so an outgoing sheet can
/// never read or reset the draft of its queued replacement.
struct ReadrFoliateNoteSheet: View {
    let presentation: ReadrFoliateNotePresentation
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var draft: String

    init(presentation: ReadrFoliateNotePresentation, onSave: @escaping (String) -> Void,
         onCancel: @escaping () -> Void) {
        self.presentation = presentation
        self.onSave = onSave
        self.onCancel = onCancel
        _draft = State(initialValue: presentation.draft)
    }

    var body: some View {
        AddNoteSheet(selectedText: presentation.selection.text, noteText: $draft,
            onSave: { onSave(draft) }, onCancel: onCancel)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
    }
}
#endif

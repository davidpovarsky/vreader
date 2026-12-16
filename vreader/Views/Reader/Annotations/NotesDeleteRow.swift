// Purpose: Bug #249 / GH #1080 — the per-row chrome wrapping each
// `HighlightsSheet` card with the committed delete affordance
// (`dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`
// `HighlightCardV4` / `StandaloneNoteCardV4` shell).
//
// The wrapper composes around a fully-built card (which the sheet supplies
// with the trailing ⋯ accessory + the phase-appropriate body override):
//   - the left-swipe drawer (`NotesSwipeActions`) revealed behind the card by
//     a horizontal drag (SwiftUI `.swipeActions` needs a `List`, which the
//     design rejects — so the swipe is a custom `DragGesture` translate, the
//     same constraint feature #56 WI-15 documented);
//   - a within-row scrim that dismisses the open action menu on tap.
//
// Generic over the card `Content` so one wrapper serves both card kinds.
//
// @coordinates-with: HighlightsSheet.swift, HighlightsSheet+Delete.swift,
//   NotesActionMenu.swift, NotesRowState.swift, HighlightAnnotationCard.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-delete.jsx`

#if canImport(UIKit)
import SwiftUI

/// Wraps one card with its delete affordance — the swipe drawer behind and
/// a dismiss scrim while the viewport presents its action menu.
struct NotesDeleteRow<Content: View>: View {
    let theme: ReaderThemeV2
    let phase: NotesRowPhase
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onRevealSwipe: () -> Void
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    /// The trailing drawer width — two 64pt cells (`NotesSwipeActions`).
    private let drawerWidth: CGFloat = 128

    private var isSwipe: Bool { phase == .swipeRevealed }
    private var isMenu: Bool { phase == .menuOpen }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Trailing swipe drawer — behind the card, revealed by the slide.
            if isSwipe {
                HStack {
                    Spacer(minLength: 0)
                    NotesSwipeActions(theme: theme, onEdit: onEdit, onDelete: onDelete)
                        .frame(width: drawerWidth)
                }
            }

            content()
                .offset(x: isSwipe ? -drawerWidth : 0)
                .animation(.spring(response: 0.32, dampingFraction: 0.85), value: isSwipe)
                // Bug #296: `.simultaneousGesture` (not `.highPriorityGesture`)
                // so the enclosing ScrollView's vertical pan is NOT starved —
                // a `DragGesture` has no axis constraint at recognition, and a
                // high-priority one claimed every vertical drag, killing scroll
                // on a viewport-filling list. Simultaneous lets the scroll win
                // vertical motion while the row still resolves horizontal
                // swipes (the resolver returns `.none` for vertical drags).
                .simultaneousGesture(swipeGesture)
                // Tap the open row to dismiss its menu without jumping to the passage.
                .overlay {
                    if isMenu {
                        Color.black.opacity(0.001)
                            .contentShape(Rectangle())
                            .onTapGesture { onDismiss() }
                            .accessibilityHidden(true)
                    }
                }
        }
    }

    /// Left-swipe to reveal the drawer; swipe back (or any rightward drag) to
    /// dismiss it. The reveal/dismiss/none decision lives in the pure
    /// `NotesSwipeResolver` seam (Bug #296) — a vertical-dominant drag resolves
    /// to `.none`, so a scroll is never treated as a swipe.
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                switch NotesSwipeResolver.outcome(
                    translationWidth: value.translation.width,
                    translationHeight: value.translation.height,
                    isSwipeRevealed: isSwipe,
                    drawerWidth: drawerWidth
                ) {
                case .reveal: onRevealSwipe()
                case .dismiss: onDismiss()
                case .none: break
                }
            }
    }
}
#endif

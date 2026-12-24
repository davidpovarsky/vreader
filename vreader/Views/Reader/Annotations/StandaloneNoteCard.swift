// Purpose: Bug #249 / GH #1080 (split from `HighlightAnnotationCard.swift`) —
// `StandaloneNoteCard`, the standalone-note card in `HighlightsSheet`'s
// unified card stream, plus its `DashedVerticalRule` accent.
//
// Split out of `HighlightAnnotationCard.swift` to keep both card files under
// the ~300-line guideline (`.claude/rules/50-codebase-conventions.md` §9)
// after Bug #249 made the cards generic over the trailing ⋯ accessory + the
// confirm/error body override. `HighlightCardV3` (the passage card),
// `HighlightSwatch`, and `AnnotationCardDateFormatter` stay in
// `HighlightAnnotationCard.swift`.
//
// JSX `StandaloneNoteCard` (the design's standalone-note card).
//
// @coordinates-with: HighlightAnnotationCard.swift, HighlightsSheet.swift,
//   HighlightsSheet+Delete.swift, AnnotationStreamItem.swift,
//   ReaderThemeV2.swift, AnnotationRecord.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-notes-unified.jsx`

import SwiftUI

// MARK: - StandaloneNoteCard

/// A standalone note uses the same content-first Readr card composition.
/// Its existing dashed spine, Standalone label and note glyph still distinguish
/// it from a passage highlight; the date/action/footer follow the note body.
///
/// Bug #249 — `metaTrailing` is an optional accessory rendered inline AFTER
/// the date (the design's ⋯ button); defaults to empty so the resting layout
/// is unchanged when no accessory is supplied.
struct StandaloneNoteCard<MetaTrailing: View, BodyOverride: View>: View {
    let theme: ReaderThemeV2
    let note: AnnotationRecord
    /// Meta sub-line — `chapter · p. N` — pre-composed by `HighlightsSheet`.
    let metaLabel: String
    let onJump: (Locator) -> Void
    /// Optional trailing accessory in the meta row (the ⋯ button).
    let metaTrailing: () -> MetaTrailing
    /// Body replacement — replaces the note body when `usesBodyOverride` is
    /// true (Bug #249's confirm strip / error chip).
    let bodyOverride: () -> BodyOverride
    /// Whether `bodyOverride` is active (an explicit flag, not a static-type
    /// check — the supplied closure is always a `_ConditionalContent` wrapper).
    let usesBodyOverride: Bool
    /// Whether tapping the row navigates. The sheet sets this `false` while a
    /// non-default interaction (menu / confirm / swipe) owns the row (Bug #249).
    let jumpEnabled: Bool

    init(
        theme: ReaderThemeV2,
        note: AnnotationRecord,
        metaLabel: String = "",
        onJump: @escaping (Locator) -> Void,
        usesBodyOverride: Bool = false,
        jumpEnabled: Bool = true,
        @ViewBuilder metaTrailing: @escaping () -> MetaTrailing = { EmptyView() },
        @ViewBuilder bodyOverride: @escaping () -> BodyOverride = { EmptyView() }
    ) {
        self.theme = theme
        self.note = note
        self.metaLabel = metaLabel
        self.onJump = onJump
        self.usesBodyOverride = usesBodyOverride
        self.jumpEnabled = jumpEnabled
        self.metaTrailing = metaTrailing
        self.bodyOverride = bodyOverride
    }

    /// Test-only hook — invokes `onJump` with the annotation's locator.
    func invokeJumpForTesting() { onJump(note.locator) }

    /// Navigate only when jump is enabled (suppressed while a row interaction
    /// is active, so an outside-tap dismisses rather than navigates).
    var body: some View {
        AnnotationCardLayout(
            theme: theme, bar: ReadrPalette(theme: theme).line, jumpEnabled: jumpEnabled,
            jumpIdentifier: "standaloneNoteShowInBook-\(note.annotationId)",
            metaLabel: metaLabel, createdAt: note.createdAt,
            usesBodyOverride: usesBodyOverride, onJump: { onJump(note.locator) },
            content: {
                Text(note.content)
                    .font(.body)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
            },
            accessory: metaTrailing, bodyOverride: bodyOverride)
    }
}

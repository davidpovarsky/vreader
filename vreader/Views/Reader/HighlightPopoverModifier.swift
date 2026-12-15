// Purpose: Feature #64 WI-4 — the unified highlight-action popover's SwiftUI
// driver: `HighlightPopoverPresenting` (the anchored-card presenter protocol),
// `HighlightPopoverRequest` (the `.readerHighlightTapped` parse helper),
// `HighlightShareItem` + `HighlightActivityView` (the host-view-independent
// share channel), and `HighlightPopoverModifier` (the `ViewModifier`).
//
// The modifier observes `.readerHighlightTapped`, drives a
// `HighlightPopoverViewModel`, routes the published content to the anchored
// presenter or a SwiftUI sheet. The action router owns the interaction and
// draft, and dispatches to the highlight, reader, clipboard and share paths.
//
// Supersedes feature #55's `NotePreviewModifier` (deleted in WI-10). The
// `HighlightPopoverPresenting` protocol is consumed here and realized by
// `UIKitHighlightPopoverPresenter` in WI-5.
//
// Key decisions:
// - The router owns a live note draft, reset when editing begins or the
//   highlight changes. Typing does not reassign the hosting controller root.
// - Root view updates cover presentation changes, such as reading to editing.
// - Share goes through a SwiftUI `.sheet(item:)` hosting `HighlightActivityView`
//   — host-view-independent, so it works whether or not a container supplies
//   a `hostViewProvider` (R2-F7).
//
// @coordinates-with: HighlightPopoverViewModel.swift, HighlightActionCardView.swift,
//   HighlightPopoverPresenter.swift, HighlightCoordinator.swift,
//   FoliateHighlightJSBridge.swift, UIKitHighlightPopoverPresenter.swift (WI-5),
//   ReaderNotifications.swift (.readerHighlightTapped)

#if canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit

// MARK: - Anchored-card presenter protocol

/// Presents the anchored `.card` form of the unified highlight popover.
/// Protocol so `HighlightPopoverModifier` is unit-testable against a fake;
/// realized by `UIKitHighlightPopoverPresenter` (WI-5).
///
/// The card remains on screen across interaction mode changes. Its editor
/// reads the current draft through its binding without rebuilding the root.
@MainActor
protocol HighlightPopoverPresenting: AnyObject {
    /// Presents the anchored card. If a card is already presented for the
    /// same highlight (`content.id`), this is treated as an `updateCard`
    /// (idempotent — no flicker, keyboard preserved). A different `content.id`
    /// supersedes the prior card.
    func presentCard(
        _ content: HighlightPopoverContent,
        theme: ReaderThemeV2,
        mode: HighlightPopoverMode,
        noteDraft: Binding<String>,
        pressedColor: NamedHighlightColor?,
        in view: UIView,
        onAction: @escaping (HighlightPopoverAction) -> Void,
        onDismiss: @escaping () -> Void
    )

    /// Updates the live card in place when its content, mode or press state changes.
    func updateCard(
        content: HighlightPopoverContent,
        mode: HighlightPopoverMode,
        pressedColor: NamedHighlightColor?
    )

    /// Updates status without replacing the native controller or callbacks.
    func updateMutationFeedback(contentID: UUID, isMutating: Bool, errorMessage: String?)

    /// Dismisses a currently-presented card, if any. `completion` runs after
    /// the dismissal finishes — or synchronously when nothing is presented.
    func dismissCard(completion: (@MainActor () -> Void)?)
}

extension HighlightPopoverPresenting {
    /// Dismiss with no completion — the common case.
    func dismissCard() { dismissCard(completion: nil) }

    /// Nonvisual test presenters retain their original presentation contract.
    func updateMutationFeedback(contentID: UUID, isMutating: Bool, errorMessage: String?) {}
}

// MARK: - Request parse helper

/// Pure-logic helper for parsing the `.readerHighlightTapped` notification.
enum HighlightPopoverRequest {
    /// Extracts the `ReaderHighlightTapEvent` from a `.readerHighlightTapped`
    /// notification. Returns `nil` for a mis-posted / nil object — defensive.
    nonisolated static func event(from notification: Notification) -> ReaderHighlightTapEvent? {
        notification.object as? ReaderHighlightTapEvent
    }

    /// Feature #1121: extracts the `ReaderHighlightEditRequest` from a
    /// `.readerHighlightEditRequested` notification (the Edit-handoff auto-open).
    /// `nil` for a mis-posted / nil object.
    nonisolated static func editRequest(from notification: Notification) -> ReaderHighlightEditRequest? {
        notification.object as? ReaderHighlightEditRequest
    }
}

// MARK: - Share channel

/// A tiny `Identifiable` wrapper around the text to share — drives the
/// modifier's `.sheet(item:)` share channel (R2-F7).
struct HighlightShareItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

/// `UIViewControllerRepresentable` wrapping `UIActivityViewController` — the
/// host-view-independent share channel. SwiftUI owns the presentation, so it
/// works whether or not a container supplies a `hostViewProvider`. Mirrors
/// `ShareSheet.swift`'s `ShareActivityView`.
struct HighlightActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif

// Native More handoff: preserve the selected notification and wait for the
// existing popover's real completed dismissal before any receiver runs.
// Each item supplies one immutable generation to selection and completion.

import Foundation
import SwiftUI

struct ReadrMorePanelPresentation: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var generation: UInt64
    let theme: ReaderThemeV2
    let panel: (UInt64) -> ReaderMorePopover
    let onDismiss: @MainActor (UInt64) -> Void

    private struct Presentation: Identifiable, Equatable {
        let id: UInt64
    }

    private var presentedItem: Binding<Presentation?> {
        let expectedGeneration = generation
        return Binding {
            // The native toolbar can retain the binding it read before the
            // tap advanced generation. Read the current item on every get.
            // Only dismissal writes belong to the captured generation.
            guard isPresented else { return nil }
            return Presentation(id: generation)
        } set: { item in
            // A previous popover's late nil write cannot close its successor.
            guard item == nil, generation == expectedGeneration else { return }
            isPresented = false
        }
    }

    private func presentationIsShown(_ item: Presentation) -> Binding<Bool> {
        Binding {
            isPresented && generation == item.id
        } set: { shown in
            guard !shown, generation == item.id else { return }
            isPresented = false
        }
    }

    func body(content: Content) -> some View {
        content.popover(item: presentedItem) { item in
            panel(item.id)
                .background {
                    ReadrPopoverDismissalObserver(
                        isPresented: presentationIsShown(item),
                        onDismiss: { onDismiss(item.id) })
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(ReadrPalette(theme: theme).elevated)
        }
    }
}

extension ReaderContainerView {
    /// Used on Back/unmount and before a new opening. Old completions become inert.
    func cancelReadrMorePresentation() {
        pendingReadrMoreNotification = nil
        readrMorePresentationGeneration &+= 1
        showMorePopover = false
    }

    func queueReadrMoreNotification(_ notification: Notification, generation: UInt64) {
        guard readerPresentationIsMounted, showMorePopover,
              generation == readrMorePresentationGeneration,
              pendingReadrMoreNotification == nil else { return }
        pendingReadrMoreNotification = (generation, notification)
    }

    func finishReadrMoreDismissal(_ generation: UInt64) {
        guard readerPresentationIsMounted, !showMorePopover,
              generation == readrMorePresentationGeneration,
              let pending = pendingReadrMoreNotification,
              pending.generation == generation else { return }
        // Clear before posting: synchronous subscribers may immediately present
        // Book Details, the inspector or a per-format bilingual setup surface.
        pendingReadrMoreNotification = nil
        NotificationCenter.default.post(pending.notification)
    }
}

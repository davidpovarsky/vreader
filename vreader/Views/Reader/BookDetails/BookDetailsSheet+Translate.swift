// Purpose: Feature #56 WI-14 — Book Details sheet host wiring for the
// "Translate entire book…" flow. Owns the confirm / status / cancel
// SwiftUI overlays; the action-row routing lives in `+Actions.swift`.
// Split out so `BookDetailsSheet.swift` stays under the rule-50 ~300-line
// guideline.
//
// The actual translate operation is owned by
// `BookTranslationCoordinator.shared` (a long-lived actor), so dismissing
// the Book Details sheet does NOT cancel a running job — the badge/banner
// continue to reflect the running job until completion.
//
// **Provider snapshot resolved at confirm time** (Codex Gate-4 medium
// finding). The reader host caches the text provider when the per-format
// container publishes it, but the active AI profile + model are read
// freshly inside `onConfirm` so the started job's config reflects the
// user's current Settings choices — not whatever was active when Book
// Details first opened.
//
// @coordinates-with: BookDetailsSheet.swift, BookDetailsSheet+Actions.swift,
//   BookTranslationViewModel.swift, TranslateBookActionRow.swift,
//   TranslateBookConfirmAlert.swift, TranslateStatusSheet.swift,
//   TranslateCancelAlert.swift, BookTranslationCoordinator.swift

#if canImport(UIKit)
import SwiftUI

/// Attaches the WI-14 translate-book overlays (confirm alert, status
/// sheet, cancel alert) to `BookDetailsSheet`'s body. Reads the
/// host-injected `BookTranslationViewModel`; if no VM is wired the
/// modifier passes through unchanged.
struct TranslateBookOverlayModifier: ViewModifier {
    let bookTitle: String
    let theme: ReaderThemeV2
    let sheet: BookDetailsSheet

    func body(content: Content) -> some View {
        if let vm = sheet.translateBookViewModel {
            content
                .modifier(TranslateBookBoundOverlay(
                    bookTitle: bookTitle, theme: theme, sheet: sheet, viewModel: vm))
        } else {
            content
        }
    }
}

/// Inner modifier that owns the `@Bindable` reference. Splitting it from
/// the wrapper above keeps the `viewModel != nil` branch clean — SwiftUI
/// does not allow `@Bindable` on an `Optional`.
private struct TranslateBookBoundOverlay: ViewModifier {
    let bookTitle: String
    let theme: ReaderThemeV2
    let sheet: BookDetailsSheet
    @Bindable var viewModel: BookTranslationViewModel

    func body(content: Content) -> some View {
        content
            .onAppear {
                // Idempotent — the VM may already be observed by the
                // reader host (`ReaderContainerView` constructs + starts
                // observing the VM when the text provider is published).
                // Re-calling `startObserving` replaces the existing
                // task with the same source, so there is no duplication.
                Task { @MainActor in await viewModel.startObserving() }
            }
            // No `stopObserving` on disappear: the reader-side banner
            // continues to need progress snapshots after Book Details
            // dismisses. The VM's observation is host-scoped (the host
            // tears it down on book close via SwiftUI state lifetime),
            // not sheet-scoped.
            .overlay {
                if viewModel.isShowingConfirmAlert,
                   let estimate = viewModel.estimate {
                    TranslateBookConfirmAlert(
                        bookTitle: bookTitle,
                        unitCount: estimate.unitCount,
                        approximateInputTokens: estimate.approximateInputTokens,
                        providerLabel: viewModel.providerLabel,
                        targetLanguage: Binding(
                            get: { viewModel.targetLanguage ?? sheet.translateBookTargetLanguage },
                            set: { viewModel.targetLanguage = $0 }),
                        theme: theme,
                        onChangeProvider: {
                            viewModel.dismissConfirm()
                            sheet.showsAISettings = true
                        },
                        onCancel: viewModel.dismissConfirm,
                        onConfirm: {
                            guard let provider = sheet.translateBookTextProvider else {
                                viewModel.dismissConfirm()
                                return
                            }
                            Task { @MainActor in
                                // The model may have changed while the alert was open.
                                guard let model = await BilingualAIReadiness.model() else {
                                    viewModel.dismissConfirm()
                                    sheet.showsAISettings = true
                                    return
                                }
                                await viewModel.confirmTranslate(
                                    textProvider: provider,
                                    targetLanguage: viewModel.targetLanguage ?? sheet.translateBookTargetLanguage,
                                    providerProfileID: model.id,
                                    config: model,
                                    style: .natural)
                            }
                        })
                }
                if viewModel.isShowingCancelAlert {
                    TranslateCancelAlert(
                        progress: viewModel.progress,
                        theme: theme,
                        onKeep: viewModel.dismissCancelAlert,
                        onConfirm: {
                            Task { @MainActor in await viewModel.confirmCancel() }
                        })
                }
            }
            .sheet(isPresented: sheet.$showsAISettings) {
                NavigationStack { NavonSettingsDestination() }
            }
            .sheet(isPresented: $viewModel.isShowingStatusSheet) {
                TranslateStatusSheet(
                    progress: viewModel.progress,
                    targetLanguageLabel: BookTranslationLanguage.displayName(
                        forKey: viewModel.targetLanguage ?? sheet.translateBookTargetLanguage),
                    providerLabel: viewModel.providerLabel,
                    theme: theme,
                    onCancelAll: viewModel.requestCancel)
            }
    }
}
#endif

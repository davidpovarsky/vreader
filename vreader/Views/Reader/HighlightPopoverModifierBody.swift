// Purpose: Feature #64 WI-4 — `HighlightPopoverModifier` (the SwiftUI
// `ViewModifier` driving the unified highlight-action popover) and its
// container-side attach helpers.
//
// Lives alongside `HighlightPopoverModifier.swift` (the protocol + parse
// helper + share types) — split so each file stays under the ~300-line
// guideline. `HighlightPopoverModifier` here is the actual `ViewModifier`.
//
// Flow:
//   .readerHighlightTapped  →  HighlightPopoverViewModel.handleTap  (async
//        lookup, out-of-order-guarded)  →  publishes HighlightPopoverContent
//   →  HighlightPopoverActionRouter.present  (takes over interaction state)
//   →  routed to the anchored `HighlightPopoverPresenting` card (.card) or a
//      SwiftUI `.sheet` (.sheet) per `HighlightPopoverPresenter.resolvedForm`.
//
// Two state holders, disjoint jobs: the view model owns the *lookup*; the
// router owns the *interaction* (mode / draft / outcome routing). The modifier
// bridges them and drives the anchored presenter's `presentCard` /
// `updateCard` / `dismissCard`.
//
// Supersedes feature #55's `NotePreviewModifier` (deleted in WI-10).
//
// @coordinates-with: HighlightPopoverModifier.swift, HighlightPopoverViewModel.swift,
//   HighlightPopoverActionRouter.swift, HighlightActionCardView.swift,
//   HighlightPopoverPresenter.swift, UIKitHighlightPopoverPresenter.swift (WI-5)

#if canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit

// MARK: - The ViewModifier

struct HighlightPopoverModifier: ViewModifier {

    /// Owns the async highlight lookup + the out-of-order tap guard.
    @State private var viewModel: HighlightPopoverViewModel
    /// Owns the popover's interaction state + action dispatch.
    @State private var router: HighlightPopoverActionRouter
    /// The anchored-card presenter (the `.card` form). Injected for testing.
    @State private var cardPresenter: any HighlightPopoverPresenting
    /// Drives the SwiftUI `.sheet` form (the `.sheet` form). `nil` ⇒ no sheet.
    @State private var sheets = ReadrNativeSheetLifecycle<ReadrHighlightSheetPresentation>()
    @State private var routerLookupRevision: UInt64 = 0
    @State private var isMounted = false
    /// Drives the share `.sheet(item:)`. Modifier-owned (NOT router-owned) and
    /// set only AFTER the popover surface has finished dismissing, so the
    /// share sheet never collides with the popover's own dismissal (R2-F7).
    @State private var shareItem: HighlightShareItem?
    /// An action to run from the popover-sheet's real `onDismiss` — used to
    /// present the share sheet only once the popover sheet has fully
    /// dismissed. `nil` ⇒ a plain dismissal.
    @State private var pendingPostSheetDismiss: (@MainActor () -> Void)?
    /// Feature #1121 WI-2: the in-flight Edit-handoff auto-open task (a settle
    /// delay before opening the editor). Cancelled + replaced by a newer edit
    /// request, and cancelled by a real highlight tap, so a stale edit can never
    /// win over what the user is doing now.
    @State private var pendingEditTask: Task<Void, Never>?
    /// The token of the latest accepted edit request — a delayed task only fires
    /// if it still matches (single-flight supersession, audit High).
    @State private var latestEditToken: UUID?
    @State private var menuHeight: CGFloat = 84
    @State private var tapSurface = HighlightTapSurface()
    @Environment(\.horizontalSizeClass) private var sizeClass

    let theme: ReaderThemeV2
    /// Optional chapter/location string for the meta row.
    let chapter: String?
    let readerToken: UUID?
    /// Resolves the reader's content `UIView` — the anchored card's
    /// `sourceView`. `nil` (or a `{ nil }` provider) ⇒ the sheet form.
    let hostViewProvider: () -> UIView?

    init(
        viewModel: HighlightPopoverViewModel,
        router: HighlightPopoverActionRouter,
        cardPresenter: any HighlightPopoverPresenting,
        theme: ReaderThemeV2,
        chapter: String?,
        readerToken: UUID? = nil,
        hostViewProvider: @escaping () -> UIView?
    ) {
        _viewModel = State(initialValue: viewModel)
        _router = State(initialValue: router)
        _cardPresenter = State(initialValue: cardPresenter)
        self.theme = theme
        self.chapter = chapter
        self.readerToken = readerToken
        self.hostViewProvider = hostViewProvider
    }

    func body(content: Content) -> some View {
        content
            .background(HighlightTapSurfaceView(surface: tapSurface).allowsHitTesting(false)
                .accessibilityHidden(true))
            .onReceive(
                NotificationCenter.default.publisher(for: .readerHighlightTapped)
            ) { note in
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken),
                      let event = HighlightPopoverRequest.event(from: note) else { return }
                // A real tap supersedes any pending Edit-handoff auto-open (audit High).
                pendingEditTask?.cancel(); pendingEditTask = nil; latestEditToken = nil
                Task { await viewModel.handleTap(placed(event), chapter: chapter) }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .readerHighlightEditRequested)
            ) { note in
                // Feature #1121 WI-2: the HighlightsSheet "Edit" handoff. Open the
                // unified card in editing mode for the requested highlight. Book
                // guard: ignore a request for a different book (a same-book
                // multi-window guard; cross-book is already a lookup no-op).
                // `sourceRect: .zero` → the card's sheet form (no per-format anchor
                // needed) → format-agnostic. A short settle lets the navigation
                // land; the task is cancellable + token-guarded so a stale edit
                // never wins over a newer edit or a real tap (audit High).
                guard ReadrReaderEventTarget.accepts(note, readerToken: readerToken),
                      let request = HighlightPopoverRequest.editRequest(from: note),
                      request.bookFingerprintKey == viewModel.bookFingerprintKey
                else { return }
                pendingEditTask?.cancel()
                latestEditToken = request.token
                pendingEditTask = Task {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled, latestEditToken == request.token else { return }
                    await viewModel.handleTap(
                        ReaderHighlightTapEvent(
                            highlightID: request.highlightID,
                            sourceRect: .zero,
                            openInEditMode: true
                        ),
                        chapter: chapter
                    )
                }
            }
            .onAppear { isMounted = true }
            .onChange(of: readerToken) { _, _ in
                // A retained modifier cannot hand an old reader's asynchronous
                // lookup or dismissal action to a newly bound reader session.
                pendingEditTask?.cancel(); pendingEditTask = nil; latestEditToken = nil
                pendingPostSheetDismiss = nil
                shareItem = nil
                sheets.cancelAll()
                router.dismiss()
                viewModel.dismiss()
            }
            .onDisappear {
                isMounted = false
                pendingEditTask?.cancel(); pendingEditTask = nil
                pendingPostSheetDismiss = nil
                sheets.cancelAll()
                router.dismiss()
                viewModel.dismiss()
            }
            .onChange(of: viewModel.presentationSnapshot) { _, newValue in
                routerLookupRevision = newValue.revision
                if let content = newValue.content {
                    // Feature #1121: open in `.editing` for an Edit-handoff
                    // auto-open; `.reading` for a normal tap.
                    router.present(content, initialMode: viewModel.presentedInitialMode, readerToken: readerToken)
                } else {
                    router.dismiss()
                }
            }
            .onChange(of: router.content) { _, _ in routePresentation() }
            .onChange(of: router.mode) { _, _ in syncLiveCard() }
            .onChange(of: router.pressedColor) { _, _ in syncLiveCard() }
            .onChange(of: router.isMutating) { _, _ in syncLiveCard() }
            .onChange(of: router.mutationErrorMessage) { _, _ in syncLiveCard() }
            .sheet(item: sheetBinding, onDismiss: { sheetDidDismiss() }) { presentation in
                HighlightActionCardView(
                    content: presentation.content,
                    theme: theme,
                    mode: router.mode,
                    form: .sheet,
                    noteDraft: router.noteDraftBinding(for: presentation.id),
                    pressedColor: router.pressedColor,
                    onAction: { action in Task { await dispatch(action, generation: presentation.id) } },
                    onDismiss: { dismissEverything(generation: presentation.id,
                        lookupRevision: presentation.lookupRevision) },
                    isMutating: router.isMutating,
                    mutationErrorMessage: router.mutationErrorMessage,
                    onMenuHeight: { menuHeight = $0 }
                )
                .presentationDetents(router.mode == .editing
                    ? [.medium, .large] : [.height(menuHeight), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(ReadrPalette(theme: theme).elevated)
            }
            .sheet(item: $shareItem) { item in
                HighlightActivityView(activityItems: [item.text])
            }
    }

    // MARK: - Presentation routing

    /// Routes the router's current `content` to the anchored card or the
    /// sheet. `nil` tears down whichever surface is up — and, when a share is
    /// pending, presents the share sheet only from the surface's REAL
    /// dismissal completion so two modals never stack (R2-F7).
    private func routePresentation() {
        let generation = router.presentationGeneration
        let lookupRevision = routerLookupRevision
        guard let content = router.content else {
            tearDownSurfaces {
                finishSurfaceDismissal(generation: generation, lookupRevision: lookupRevision)
            }
            return
        }
        let host = hostViewProvider() ?? (sizeClass == .regular ? tapSurface.view : nil)
        let lineCount = content.note?
            .components(separatedBy: .newlines).count ?? 0
        let form = HighlightPopoverPresenter.resolvedForm(
            for: content,
            isVoiceOverRunning: UIAccessibility.isVoiceOverRunning,
            noteLineCount: lineCount,
            hasHostView: host != nil
        )
        switch form {
        case .sheet:
            cardPresenter.dismissCard {
                guard isMounted, router.presentationGeneration == generation,
                      router.content != nil else { return }
                sheets.present(ReadrHighlightSheetPresentation(id: generation,
                    content: content, lookupRevision: lookupRevision))
            }
        case .card:
            if let active = sheets.active {
                sheets.dismiss(id: active.id)
                return
            }
            guard let host else {
                // resolvedForm returns .card only when hasHostView — defensive.
                sheets.present(ReadrHighlightSheetPresentation(id: generation,
                    content: content, lookupRevision: lookupRevision))
                return
            }
            cardPresenter.presentCard(
                content,
                theme: theme,
                mode: router.mode,
                noteDraft: router.noteDraftBinding(for: generation),
                pressedColor: router.pressedColor,
                in: host,
                onAction: { action in Task { await dispatch(action, generation: generation) } },
                onDismiss: { dismissEverything(generation: generation, lookupRevision: lookupRevision) }
            )
            cardPresenter.updateMutationFeedback(contentID: content.id,
                isMutating: router.isMutating, errorMessage: router.mutationErrorMessage)
        }
    }

    /// Applies presentation changes to the anchored card. Both forms get live
    /// draft updates through their binding, without replacing the editor.
    /// On a wide screen the menu opens beside the highlight, in the space of the view behind the page.
    private func placed(_ event: ReaderHighlightTapEvent) -> ReaderHighlightTapEvent {
        guard hostViewProvider() == nil, sizeClass == .regular else { return event }
        guard let rect = event.windowRect, let view = tapSurface.view, view.window != nil else {
            return ReaderHighlightTapEvent(highlightID: event.highlightID, sourceRect: .zero,
                                           openInEditMode: event.openInEditMode)
        }
        return ReaderHighlightTapEvent(highlightID: event.highlightID,
            sourceRect: view.convert(rect, from: nil), openInEditMode: event.openInEditMode)
    }

    private func syncLiveCard() {
        guard let content = router.content, sheets.active == nil else { return }
        cardPresenter.updateCard(
            content: content, mode: router.mode,
            pressedColor: router.pressedColor
        )
        cardPresenter.updateMutationFeedback(contentID: content.id,
            isMutating: router.isMutating, errorMessage: router.mutationErrorMessage)
    }

    // MARK: - Surface teardown (completion-aware)

    /// Tears down whichever popover surface is currently up and runs
    /// `completion` from the surface's REAL dismissal completion — so a
    /// follow-up surface (the share sheet) is presented only after the popover
    /// has fully dismissed, never stacking two modals.
    ///
    /// - Sheet form: stash `completion` in `pendingPostSheetDismiss` and clear
    ///   `sheetContent`. SwiftUI fires the `.sheet`'s `onDismiss` →
    ///   `sheetDidDismiss`, which runs the stashed action.
    /// - Card form (or nothing presented): `dismissCard(completion:)` runs the
    ///   completion from the popover's real dismiss completion — or
    ///   synchronously when nothing is presented.
    private func tearDownSurfaces(then completion: @escaping @MainActor () -> Void) {
        if sheets.active != nil {
            pendingPostSheetDismiss = completion
            sheets.cancelAll()
        } else {
            cardPresenter.dismissCard(completion: completion)
        }
    }

    /// Fired by the popover `.sheet`'s `onDismiss` — the real completion hook.
    /// Runs any stashed post-dismiss action (share follow-up); otherwise it is
    /// a plain dismissal.
    private func sheetDidDismiss() {
        let outgoing = sheets.didDismiss()
        let action = pendingPostSheetDismiss
        pendingPostSheetDismiss = nil
        action?()
        if let outgoing {
            finishSurfaceDismissal(generation: outgoing.id, lookupRevision: outgoing.lookupRevision)
        }
        if isMounted, sheets.active == nil, router.content != nil {
            routePresentation()
        }
    }

    private var sheetBinding: Binding<ReadrHighlightSheetPresentation?> {
        Binding(get: { sheets.item }, set: { if $0 == nil { sheets.beginInteractiveDismissal() } })
    }

    /// The old sheet/card may finish after another tap's lookup or presentation.
    /// Only its own generation can consume a handoff or re-arm the view model.
    private func finishSurfaceDismissal(generation: UUID, lookupRevision: UInt64) {
        guard isMounted, viewModel.currentLookupRevision == lookupRevision,
              router.presentationGeneration == generation else { return }
        if let text = router.takePendingShareText() { shareItem = HighlightShareItem(text: text) }
        router.takePendingReaderAction()?.post()
        if router.dismiss(ifPresentationGeneration: generation) {
            _ = viewModel.dismiss(ifLookupRevision: lookupRevision)
        }
    }

    // MARK: - Action dispatch

    private func dispatch(_ action: HighlightPopoverAction, generation: UUID) async {
        guard isMounted, router.presentationGeneration == generation else { return }
        await router.route(action)
        // A `.success` recolor / save rebuilt `router.content`; the live card
        // refresh rides `onChange(of: router.content)` → `routePresentation`.
        // A `.share` cleared `router.content` + set `pendingShareText`;
        // `routePresentation`'s nil-branch tears the surface down and presents
        // the share sheet from the real dismiss completion.
    }

    /// Tears down every popover surface and the view-model + router state.
    /// Used by plain-dismiss paths (× button, scrim tap, sheet drag-down).
    private func dismissEverything(generation: UUID, lookupRevision: UInt64) {
        guard router.presentationGeneration == generation,
              viewModel.currentLookupRevision == lookupRevision else { return }
        sheets.cancelAll()
        pendingPostSheetDismiss = nil
        cardPresenter.dismissCard()
        router.dismiss()
        _ = viewModel.dismiss(ifLookupRevision: lookupRevision)
    }
}

// MARK: - Attach helpers

/// The page's area, as a view a popover can be anchored in.
@MainActor
final class HighlightTapSurface {
    weak var view: UIView?
}

private struct HighlightTapSurfaceView: UIViewRepresentable {
    let surface: HighlightTapSurface

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        surface.view = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) { surface.view = uiView }
}

extension View {
    /// Feature #64 WI-4 — attach the unified highlight-action popover to a
    /// reader container. The modifier observes `.readerHighlightTapped`,
    /// resolves the tapped highlight, and presents the anchored card or the
    /// bottom sheet.
    @MainActor
    func unifiedHighlightPopoverPresenter(
        viewModel: HighlightPopoverViewModel,
        router: HighlightPopoverActionRouter,
        cardPresenter: (any HighlightPopoverPresenting)? = nil,
        theme: ReaderThemeV2,
        chapter: String? = nil,
        readerToken: UUID? = nil,
        hostViewProvider: @escaping () -> UIView?
    ) -> some View {
        modifier(
            HighlightPopoverModifier(
                viewModel: viewModel,
                router: router,
                cardPresenter: cardPresenter ?? UIKitHighlightPopoverPresenter(),
                theme: theme,
                chapter: chapter,
                readerToken: readerToken,
                hostViewProvider: hostViewProvider
            )
        )
    }

    /// Feature #64 WI-4 — container-friendly attach point. Builds the
    /// `HighlightPopoverViewModel` (over the `PersistenceActor` `HighlightLookup`)
    /// and the `HighlightPopoverActionRouter` (over the supplied
    /// `HighlightMutating`) when `modelContainer` is non-nil; otherwise the
    /// view is returned unchanged (inert in a SwiftUI preview / test).
    ///
    /// `mutating` is the format's highlight-mutation boundary — a
    /// `HighlightCoordinator` for the `HighlightRenderer`-backed formats, the
    /// Foliate mutator for AZW3/MOBI (WI-9). `hostViewProvider` defaults to
    /// `{ nil }` — a container that passes `{ nil }` gets the bottom-sheet
    /// form (`resolvedForm` degrades the card with no host).
    @ViewBuilder
    func unifiedHighlightPopoverPresenterIfAvailable(
        modelContainer: ModelContainer?,
        bookFingerprintKey: String,
        mutating: (any HighlightMutating)?,
        theme: ReaderThemeV2,
        chapter: String? = nil,
        readerToken: UUID? = nil,
        hostViewProvider: @escaping () -> UIView? = { nil }
    ) -> some View {
        if let modelContainer, let mutating {
            self.unifiedHighlightPopoverPresenter(
                viewModel: HighlightPopoverViewModel(
                    persistence: PersistenceActor(modelContainer: modelContainer),
                    bookFingerprintKey: bookFingerprintKey
                ),
                router: HighlightPopoverActionRouter(mutating: mutating),
                theme: theme,
                chapter: chapter,
                readerToken: readerToken,
                hostViewProvider: hostViewProvider
            )
        } else {
            self
        }
    }
}
#endif

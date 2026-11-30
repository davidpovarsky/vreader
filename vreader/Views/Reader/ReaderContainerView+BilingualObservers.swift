// Concrete observer boundary for the bilingual host integration. The two
// notifications keep their original order; state remains owned by the reader.
import SwiftUI
import Foundation

struct ReadrBilingualHostObservers: ViewModifier {
    let onBilingualChange: (Notification) -> Void
    let onProviderAvailable: (Notification) -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .readerBilingualDidChange),
                       perform: onBilingualChange)
            .onReceive(NotificationCenter.default.publisher(for: .readerBookTranslationTextProviderAvailable),
                       perform: onProviderAvailable)
    }
}

extension ReaderContainerView {
    func handleBilingualChromeChange(_ notification: Notification) {
        // Feature #56 WI-10: mirror the per-format host's
        // bilingual VM state into the parent so the chrome
        // (pill + More-menu row) can render without crossing the
        // host boundary. The host posts on enable/disable +
        // language/granularity change; the userInfo carries the
        // book's `fingerprintKey` so an unrelated host (e.g. a
        // second reader off-screen) does not pollute this state.
        let key = notification.userInfo?["fingerprintKey"] as? String
        guard key == book.fingerprintKey else { return }
        let enabled = notification.userInfo?["isEnabled"] as? Bool
        let language = notification.userInfo?["targetLanguage"] as? String
        // The current `postDidChange()` in BilingualReadingViewModel
        // only sends `fingerprintKey`; fall back to a paint based
        // on the presence of the notification — if we got here for
        // this book, the host wants the chrome refreshed. The
        // explicit fields are forward-looking for richer payloads.
        if let enabled { bilingualActive = enabled }
        if let language { bilingualLanguage = language }
        // Feature #99 WI-3: the granularity key is additive (older
        // posts lack it) — only overwrite when present.
        if let granularity = notification.userInfo?["granularity"] as? String {
            bilingualGranularity = granularity
        }
    }

    func handleBookTranslationProviderAvailable(_ notification: Notification) {
        // Feature #56 WI-14 — the active per-format reader container
        // has constructed its ChapterTextProviding adapter and is
        // publishing it to the host so the Book Details translate-
        // book entry point can use it. Cache the provider for this
        // book; the VM is constructed lazily so we don't pay the
        // cost for users who never open Book Details. **Provider
        // config is NOT resolved here** — a user may not tap the
        // translate row for minutes, and the active profile could
        // have changed in the meantime. We re-resolve at confirm
        // time so the snapshot reflects the user's choices at the
        // moment they commit (Codex Gate-4 medium-finding follow-up).
        let key = notification.userInfo?["fingerprintKey"] as? String
        guard key == book.fingerprintKey else { return }
        if resolvedFingerprintFormat == .pdf {
            guard ReadrReaderEventTarget.accepts(notification,
                readerToken: resolvedAICoordinator.readerToken) else { return }
            if notification.userInfo?["sourceUnavailable"] as? Bool == true {
                translateBookTextProvider = nil
                reTranslateVM?.dismiss()
                reTranslateVM = nil
                return
            }
        }
        guard let provider = notification.object as? (any ChapterTextProviding) else { return }
        translateBookTextProvider = provider
        if translateBookVM == nil {
            let vm = BookTranslationViewModel(
                bookFingerprintKey: book.fingerprintKey,
                coordinator: BookTranslationCoordinator.shared)
            translateBookVM = vm
            // Reader-side observation — keeps `ReaderTranslateBanner`
            // in sync regardless of whether Book Details is open.
            // Without this the banner only updated while the Book
            // Details overlay was mounted (Codex Gate-4 round-2 H1).
            Task { @MainActor in await vm.startObserving() }
        }
        // Feature #98 WI-2: provider arrival is the resume trigger
        // for an expiry-interrupted whole-book job (the only moment
        // a text provider exists). The coordinator's one-job-per-book
        // invariant absorbs duplicate calls; on an actual resume,
        // re-subscribe the VM — its previous stream (if any)
        // finished at the expiry.
        let resumeKey = book.fingerprintKey
        Task { @MainActor in
            let resumed = await BookTranslationCoordinator.shared
                .resumeInterruptedJob(
                    bookFingerprintKey: resumeKey, textProvider: provider)
            if resumed { await translateBookVM?.restartObserving() }
        }
    }
}

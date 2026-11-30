// Readium Note uses its consumed native selection's exact quote/href anchor.
// The shared draft session keeps that capture and the editor across async failure.
#if canImport(UIKit)
import SwiftUI
import ReadiumNavigator

struct ReadiumAnnotationObservers: ViewModifier {
    let presenter: ReadrNoteDraftPresenter
    let bookFingerprintKey: String
    let readerToken: UUID?
    let onAnnotationRequested: (Notification) -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .readerAnnotationRequested)) {
                onAnnotationRequested($0)
            }
            .modifier(ReadrNoteDraftSheet(presenter: presenter,
                bookFingerprintKey: bookFingerprintKey, readerToken: readerToken))
    }
}

extension ReadiumEPUBHost {
    var annotationObservers: ReadiumAnnotationObservers {
        ReadiumAnnotationObservers(presenter: readiumNoteDrafts,
            bookFingerprintKey: fingerprint.canonicalKey,
            readerToken: readerToken ?? aiDocumentFallbackToken,
            onAnnotationRequested: { handleReadiumAnnotationRequested($0) })
    }

    @MainActor
    func handleReadiumAnnotationRequested(_ note: Notification) {
        let targetToken = readerToken ?? aiDocumentFallbackToken
        guard ReadrReaderEventTarget.accepts(note, readerToken: targetToken) else { return }
        let token = note.userInfo?["selectionRequestToken"] as? UUID
        guard let selection = readiumSelectionTokenCache.resolve(token: token),
              let inputs = ReadiumSelectionHighlightBuilder.makeInputs(from: selection, fingerprint: fingerprint),
              let coordinator = highlightCoordinator else { return }
        // The native token is consumed once. Retry uses these immutable inputs,
        // never a later selection or whichever href is currently visible.
        readiumNoteDrafts.present(ReadrNoteDraftSession.readium(inputs: inputs,
            readerToken: targetToken, highlightCoordinator: coordinator,
            onClose: { [navCommander] in navCommander.clearSelection() }))
    }
}
#endif

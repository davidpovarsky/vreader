#if canImport(UIKit)
import SwiftUI

extension EPUBReaderContainerView {
    @MainActor
    func attachNarrationDocumentProvider() {
        guard let readerToken, let metadata = viewModel.metadata,
              let fingerprint = DocumentFingerprint(canonicalKey: viewModel.bookFingerprintKey) else { return }
        detachNarrationDocumentProvider()
        let provider = ReadrLegacyEPUBDocumentProvider(fingerprint: fingerprint, parser: parser,
            spineItems: metadata.spineItems, currentLocator: { [weak viewModel] in viewModel?.makeCurrentLocator() })
        narrationDocumentProvider = provider
        narrationDocumentRegistration = AIDocumentProviderRegistry.shared.attach(provider,
            for: .init(fingerprintKey: fingerprint.canonicalKey, readerToken: readerToken))
    }

    @MainActor
    func detachNarrationDocumentProvider() {
        narrationDocumentProvider?.detach()
        if let registration = narrationDocumentRegistration { AIDocumentProviderRegistry.shared.detach(registration) }
        narrationDocumentRegistration = nil
        narrationDocumentProvider = nil
    }
}
#endif

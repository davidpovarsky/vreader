// Shared library jacket. Without artwork it is Yuedu's generated cover.
// VReader still owns custom-cover loading and stable book identity.
import SwiftUI

struct BookCoverArtView: View {
    let image: UIImage?
    let fingerprintKey: String
    let title: String
    let author: String?
    var cornerRadius: CGFloat = LibraryCardTokens.cardCoverCornerRadius

    var previewSource: BookCoverPreviewStore.Source? = nil
    @State private var previewImage: UIImage?
    @State private var loadedRequest: PreviewRequest?

    init(image: UIImage?, fingerprintKey: String, title: String, author: String?,
         cornerRadius: CGFloat = LibraryCardTokens.cardCoverCornerRadius,
         previewSource: BookCoverPreviewStore.Source? = nil) {
        self.image = image
        self.fingerprintKey = fingerprintKey
        self.title = title
        self.author = author
        self.cornerRadius = cornerRadius
        self.previewSource = previewSource
    }

    private struct PreviewRequest: Hashable {
        let key: String
        let source: BookCoverPreviewStore.Source?
        let hasCustomImage: Bool
    }

    private var request: PreviewRequest {
        PreviewRequest(key: fingerprintKey, source: previewSource, hasCustomImage: image != nil)
    }

    private var artwork: UIImage? {
        image ?? (loadedRequest == request ? previewImage : nil)
    }

    static func usesGenerativeFallback(hasImage: Bool) -> Bool { !hasImage }

    /// Compatibility seam for the unchanged stored-style derivation contract.
    /// Library presentation uses `GeneratedBookCover`, whose tone comes from the title.
    var generativeStyleForTesting: GenerativeCoverStyle {
        GenerativeCoverStyle.style(forFingerprintKey: fingerprintKey)
    }

    var body: some View {
        Color.clear
            .aspectRatio(LibraryCardTokens.coverAspectRatio, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                GeometryReader { geometry in
                    let ratio = artwork.map {
                        min(1, max(0.55, $0.size.width / max(1, $0.size.height)))
                    } ?? LibraryCardTokens.coverAspectRatio
                    let width = min(geometry.size.width, geometry.size.height * ratio)
                    let height = min(geometry.size.height, geometry.size.width / ratio)
                    jacket
                        .frame(width: width, height: height)
                        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .stroke(.black.opacity(0.08), lineWidth: 0.5)
                        }
                        .shadow(color: .black.opacity(0.16), radius: 10, y: 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            }
            .accessibilityHidden(true)
            .reportsCoverImage(artwork)
            .task(id: request) {
                let current = request
                previewImage = nil
                loadedRequest = nil
                guard !current.hasCustomImage, let source = current.source else { return }
                let data = await BookCoverPreviewStore.shared.preview(for: current.key, source: source)
                guard !Task.isCancelled, current == request else { return }
                previewImage = data.flatMap { UIImage(data: $0) }
                loadedRequest = current
            }
    }

    @ViewBuilder private var jacket: some View {
        if let artwork {
            Image(uiImage: artwork)
                .resizable()
                .scaledToFill()
                .overlay {
                    LinearGradient(
                        colors: [.white.opacity(0.10), .clear, .black.opacity(0.06)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
        } else {
            GeneratedBookCover(title: title, author: author)
        }
    }
}

// Shared library jacket, ported from Readr's BookCoverView/Slot.
// VReader still owns custom-cover loading and stable book identity.
import SwiftUI

struct BookCoverArtView: View {
    let image: UIImage?
    let fingerprintKey: String
    let title: String
    let author: String?
    var cornerRadius: CGFloat = LibraryCardTokens.cardCoverCornerRadius

    static func usesGenerativeFallback(hasImage: Bool) -> Bool { !hasImage }

    /// Compatibility seam for the unchanged stored-style derivation contract.
    /// Library presentation now uses the source Readr jacket, not those styles.
    var generativeStyleForTesting: GenerativeCoverStyle {
        GenerativeCoverStyle.style(forFingerprintKey: fingerprintKey)
    }

    var body: some View {
        Color.clear
            .aspectRatio(LibraryCardTokens.coverAspectRatio, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                GeometryReader { geometry in
                    let ratio = image.map {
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
    }

    @ViewBuilder private var jacket: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .overlay {
                    LinearGradient(
                        colors: [.white.opacity(0.10), .clear, .black.opacity(0.06)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
        } else {
            ReadrCoverPlaceholder(title: title, author: author)
        }
    }
}

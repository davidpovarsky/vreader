// Adapted from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
import SwiftUI
struct HomeBookCard: View {
    let content: HomeCardContent
    let coverWidth: CGFloat
    /// Keeps two title lines and the status line even when the text is shorter, so cards
    /// stacked in 多行橫向輪播 and 固定封面網格 line up row by row.
    var reservesTextSpace = false

    private var coverSize: CGSize {
        CGSize(width: coverWidth, height: coverWidth / DSLayout.discoverCoverAspectRatio)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HomeCardCover(cover: content.cover, title: content.title, author: content.author, size: coverSize)
                .overlay(alignment: .bottom) {
                    if let progress = content.progress { HomeProgressBar(progress: progress) }
                }
                .padding(.bottom, DSSpacing.sm)
            if reservesTextSpace {
                // The tallest text a card can have, unseen, holds the room; the card's own
                // text sits at its top, so short text leaves the space below, not between lines.
                ZStack(alignment: .topLeading) {
                    text(title: "\n", author: " ", detail: " ").hidden()
                    text(title: content.title, author: content.author, detail: content.seriesAndDetail)
                }
            } else {
                text(title: content.title, author: content.author, detail: content.seriesAndDetail)
            }
        }
        // Cards in a row align at the top, as Apple Books' do, whatever each one's text runs to.
        .frame(width: coverWidth, alignment: .topLeading)
        .contentShape(Rectangle())
    }

    private func text(title: String, author: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(title)
                .font(DSFont.subheadline.weight(.semibold))
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !author.isEmpty {
                Text(author)
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(1)
            }
            if let detail {
                Text(detail)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(1)
            }
        }
    }

}

/// How far a shelf copy is read, along its cover or under 大型閱讀卡片's text. Hidden from
/// VoiceOver: the card's label already says it.
struct HomeProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(DSColor.neutralControlFill)
                Rectangle().fill(DSColor.accent).frame(width: proxy.size.width * progress)
            }
        }
        .frame(height: DSLayout.homeCardProgressHeight)
        .accessibilityHidden(true)
    }
}

struct HomeCardCover: View {
    let cover: HomeCardContent.Cover
    let title: String
    let author: String
    let size: CGSize

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        // The shelf's 封面圓角 (外觀主題 → 預設封面), so a book is cut the same on 探索 as on the
        // shelf: a fixed 2 pt here read as a different cover (feedback #45). Read in `body`,
        // so the setting's observation rebuilds the card when it changes.
        let shape = RoundedRectangle(cornerRadius: DSRadius.searchListCover, style: .continuous)
        Group {
            if redactionReasons.contains(.placeholder) {
                shape.fill(DSColor.neutralControlFill)
                    .frame(width: size.width, height: size.height)
            } else {
                HomeCoverArtwork(cover: cover, title: title, author: author, size: size)
                    .frame(width: size.width, height: size.height)
                    .clipShape(shape)
                    .shadow(color: DSColor.searchListCoverShadow, radius: DSLayout.searchListCoverShadowRadius,
                            y: DSLayout.searchListCoverShadowY)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The artwork alone, filling whatever frame it is given, for a hero that frames, clips and
/// blurs it itself (作品詳情). `size` is the size it is mostly drawn at, which the shelf's
/// artwork and the cover pipeline size their images for.

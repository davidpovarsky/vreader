// Yuedu's shelf caption: footnote title and one-line caption author.
import SwiftUI

struct ReadrBookCaption: View {
    let title: String
    let author: String?
    var spacing: CGFloat = DSSpacing.xxs

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(title)
                .lineLimit(2)
                .font(DSFont.bookshelfGridTitle)
                .foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(author?.isEmpty == false ? (author ?? " ") : " ")
                .font(DSFont.caption2)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1, reservesSpace: true)
                .accessibilityHidden(author?.isEmpty != false)
        }
        .multilineTextAlignment(.leading)
    }
}

/// The original saved progress supplies both the hairline and caption.
/// No new progress estimate or reader-position calculation is introduced.
struct ReadrBookProgress: View {
    let book: LibraryBookItem
    var showsUnstartedCaption = false

    private var fraction: Double {
        switch book.readingProgressState {
        case .notStarted: return 0
        case .finished: return 1
        case .inProgress(let value): return value
        }
    }

    private var caption: String? {
        switch book.readingProgressState {
        case .notStarted: return showsUnstartedCaption ? String(localized: "Not started") : nil
        case .finished: return String(localized: "Finished")
        case .inProgress: return "\(Int((fraction * 100).rounded()))%"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(DSColor.separator)
                    Rectangle().fill(DSColor.accent)
                        .frame(width: geometry.size.width * CGFloat(fraction))
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)
            Text(caption ?? " ")
                .font(DSFont.caption2)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1, reservesSpace: true)
                .accessibilityHidden(caption == nil)
        }
    }
}

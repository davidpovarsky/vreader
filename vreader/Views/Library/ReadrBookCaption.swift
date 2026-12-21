// Readr's reserved two-line serif title and one-line author caption.
import SwiftUI

struct ReadrBookCaption: View {
    let title: String
    let author: String?
    var spacing: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ZStack(alignment: .topLeading) {
                Text("A\nA").hidden().accessibilityHidden(true)
                Text(title).lineLimit(2)
            }
            .readrSerif(13, weight: .semibold, relativeTo: .callout)
            .foregroundStyle(ReadrDesign.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(author?.isEmpty == false ? (author ?? " ") : " ")
                .readrSans(11, relativeTo: .caption)
                .foregroundStyle(ReadrDesign.muted)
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
                    Rectangle().fill(ReadrDesign.line)
                    Rectangle().fill(ReadrDesign.ink)
                        .frame(width: geometry.size.width * CGFloat(fraction))
                }
            }
            .frame(height: 2)
            .accessibilityHidden(true)
            Text(caption ?? " ")
                .readrSans(11, relativeTo: .caption)
                .foregroundStyle(ReadrDesign.muted)
                .lineLimit(1, reservesSpace: true)
                .accessibilityHidden(caption == nil)
        }
    }
}

import SwiftUI

enum ReadrReadingLayout: String, CaseIterable {
    case scroll, singlePage, twoPages

    var title: String {
        switch self {
        case .scroll: return "Scroll"
        case .singlePage: return "Single page"
        case .twoPages: return "Two pages"
        }
    }

    /// Legacy EPUB/Foliate remain available in their proven layouts. A
    /// converted Kindle book routed to Readium has the same capability as
    /// EPUB; callers can explicitly provide that actual-engine capability.
    @MainActor
    static func supportsFacingPages(format: BookFormat?, readium: Bool) -> Bool {
        switch format {
        case .txt, .md: return true
        case .epub: return readium
        case .azw3, .pdf, nil: return false
        }
    }
}

struct ReadrReadingLayoutControl: View {
    @Binding var selection: ReadrReadingLayout
    let supportsFacingPages: Bool
    let theme: ReaderThemeV2
    var onSelection: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var choices: [ReadrReadingLayout] {
        supportsFacingPages ? [.scroll, .singlePage, .twoPages] : [.scroll, .singlePage]
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 2) { buttons }
            } else {
                HStack(spacing: 2) { buttons }
            }
        }
        .padding(2)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ReadrPalette(theme: theme).line, lineWidth: 1))
    }

    @ViewBuilder private var buttons: some View {
        ForEach(choices, id: \.self) { choice in
            let selected = choice == selection
            Button { selection = choice; onSelection() } label: {
                Text(choice.title)
                    .readrSans(11.5, weight: selected ? .semibold : .medium, relativeTo: .caption)
                    .foregroundStyle(selected ? ReadrPalette(theme: theme).ink : ReadrPalette(theme: theme).muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(selected ? ReadrPalette(theme: theme).paper : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choice.title)
            .accessibilityIdentifier("readrLayout_\(choice.rawValue)")
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

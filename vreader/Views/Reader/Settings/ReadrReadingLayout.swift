import SwiftUI

enum ReadrReadingLayout: String, CaseIterable {
    case scroll, singlePage, twoPages

    var title: String {
        switch self {
        case .scroll: return String(localized: "Scroll")
        case .singlePage: return String(localized: "Single page")
        case .twoPages: return String(localized: "Two pages")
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
    let choices: [ReadrReadingLayout]
    let theme: ReaderThemeV2
    var onSelection: () -> Void = {}

    var body: some View {
        Picker("Layout", selection: Binding(get: { selection }, set: { selection = $0; onSelection() })) {
            ForEach(choices, id: \.self) { choice in
                Text(choice.title).tag(choice)
                    .accessibilityIdentifier("readrLayout_\(choice.rawValue)")
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

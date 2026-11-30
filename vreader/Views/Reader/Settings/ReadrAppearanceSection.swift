// Readr AppearancePopover's captioned group. Unlike a List Section this has
// explicit layout in a ScrollView, retaining every VReader control and footer.
import SwiftUI

struct ReadrAppearanceSection<Content: View, Header: View, Footer: View>: View {
    private let content: Content
    private let header: Header
    private let footer: Footer

    init(
        @ViewBuilder content: () -> Content,
        @ViewBuilder header: () -> Header = { EmptyView() },
        @ViewBuilder footer: () -> Footer = { EmptyView() }
    ) {
        self.content = content()
        self.header = header()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
                .accessibilityAddTraits(.isHeader)
            content
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

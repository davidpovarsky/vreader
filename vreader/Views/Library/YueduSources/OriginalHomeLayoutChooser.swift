// Adapted from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
import SwiftUI
struct HomeLayoutGallery: View {
    let choices: [HomeLayoutStyle]
    var current: HomeSectionLayout?
    let sample: HomeLayoutSample
    /// The choices' accessibility identifiers, `<prefix>.<layout>`.
    let identifierPrefix: String
    let choose: (HomeLayoutStyle) -> Void
    /// The gallery's width, which the previews size their covers from, as the home's rows do
    /// (`homeRowWidth`): a lazy stack makes a preview again as it scrolls back to it, and one
    /// that measured its own width a pass later grew under the finger (回饋中心 #198).
    @State private var width: CGFloat = 0

    var body: some View {
        ScrollView {
            LazyVStack(spacing: DSSpacing.xxl) {
                ForEach(choices) { style in
                    choice(style)
                }
            }
            .padding(.vertical, DSSpacing.xl)
            .environment(\.homeRowWidth, width > 0 ? width : nil)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(DSColor.surface.ignoresSafeArea())
        .accessibilityIdentifier(identifierPrefix + ".gallery")
    }

    private func choice(_ style: HomeLayoutStyle) -> some View {
        let isCurrent = current?.style == style
        return Button { choose(style) } label: {
            VStack(spacing: DSSpacing.md) {
                // The current layout as set.
                HomeLayoutPreview(layout: current.flatMap { $0.style == style ? $0 : nil } ?? HomeSectionLayout(style: style),
                                  sample: sample)
                HStack(spacing: DSSpacing.xs) {
                    if isCurrent {
                        Image(systemName: "checkmark")
                            .font(DSFont.body.weight(.semibold))
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                    Text(yueduSourceLocalized(style.titleKey))
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DSSpacing.lg)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ExploreTileButtonStyle())
        // The name is the choice; the preview shows it and is not read.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(yueduSourceLocalized(style.titleKey))
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("\(identifierPrefix).\(style.rawValue)")
    }
}

/// A layout at its real size, with the books that suit it: a sideways one runs past the
/// screen's edge, one read downwards stops after `DSLayout.homeLayoutPreviewRows` rows. Nothing
/// in it can be touched or read.
struct HomeLayoutPreview: View {
    let layout: HomeSectionLayout
    let sample: HomeLayoutSample

    var body: some View {
        content
            .scrollDisabled(true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        if layout.style.drawsLists {
            HomeSectionLists(layout: layout, collections: sample.collections(for: layout.style),
                             contents: sample.listContents, open: { _ in })
        } else if sample.cards(for: layout.style).isEmpty {
            HomeSectionCards(layout: layout, cards: (0..<6).map(HomeCardContent.placeholder),
                             rowID: "layoutPreview.\(layout.rawValue)", hasShowAll: false, open: { _, _ in },
                             previewRows: DSLayout.homeLayoutPreviewRows)
                .redacted(reason: .placeholder)
        } else {
            HomeSectionCards(layout: layout, cards: sample.cards(for: layout.style), rowID: "layoutPreview.\(layout.rawValue)",
                             hasShowAll: false, open: { _, _ in }, previewRows: DSLayout.homeLayoutPreviewRows)
        }
    }
}

/// The form's 呈現方式, pushed.
struct HomeLayoutChoicePage: View {
    let choices: [HomeLayoutStyle]
    let current: HomeSectionLayout
    let sample: HomeLayoutSample
    let choose: (HomeLayoutStyle) -> Void
    @State private var isDone = false

    var body: some View {
        HomeLayoutGallery(choices: choices, current: current, sample: sample,
                          identifierPrefix: "homeSection.layoutChoice") { style in
            choose(style)
            isDone = true
        }
            .navigationTitle(yueduSourceLocalized("呈現方式"))
            .toolbarTitleDisplayMode(.inline)
            .background { HomeLayoutChoiceDismissal(isDone: isDone) }
    }
}

/// Leaves the page once a layout is chosen. A leaf, so that `dismiss` invalidates only itself and
/// not the gallery's previews.
private struct HomeLayoutChoiceDismissal: View {
    let isDone: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Color.clear.onChange(of: isDone) { _, done in
            if done { dismiss() }
        }
    }
}


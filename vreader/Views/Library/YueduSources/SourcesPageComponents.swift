// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/SharedUI/Components/Components.swift (themedAppSurface),
// Modules/SharedUI/Components/SettingsRows.swift (UnavailableLabel, UnavailableActions),
// Modules/SharedUI/Adaptive/AdaptiveLayout.swift (AdaptiveSheetContainer),
// Modules/SharedUI/DesignSystem/InterfaceEffects.swift (interfaceSectionSurface),
// Modules/Features/BookSource/BookSourceListView.swift (emptyView),
// Modules/Features/Bookshelf/OPDSImportView.swift (feed rows) and
// Modules/Features/Explore/PublicLibrary/PublicLibraryBooksView.swift (grid, card, load more).
// Classic appearance only: no themes, page pictures or frosted glass.

import SwiftUI

/// Upstream DSLayout values the Sources pages need.
enum SourcesLayout {
    static let readableCompactWidth: CGFloat = 640
    static let readableExpandedWidth: CGFloat = 900
    static let readableWideWidth: CGFloat = 980
    static let listCoverHeight: CGFloat = 96
    static let listCoverWidth: CGFloat = 64
    static let folderSymbolWidth: CGFloat = 28
    static let minimumGridCoverWidth: CGFloat = 148
    static let detailCoverWidth: CGFloat = 196
    static let detailCoverHeight: CGFloat = 294
    static let detailCoverShadow = Color.black.opacity(0.16)
}

extension View {
    /// `themedAppSurface` in the classic appearance: the grouped page behind a list, form or
    /// scroll view, up under the navigation bar.
    func sourcesPageSurface() -> some View {
        scrollContentBackground(.hidden)
            .background { DSColor.groupedBackground.ignoresSafeArea() }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .tint(DSColor.accent)
    }

    /// `interfaceSectionSurface`: the card a list section or row sits on.
    func sourcesSectionSurface() -> some View {
        listRowBackground(DSColor.surface)
    }

    /// `AdaptiveSheetContainer`: full width on a phone, a centred column on an iPad.
    func sourcesReadableWidth(_ maxWidth: CGFloat) -> some View {
        modifier(SourcesReadableWidth(maxWidth: maxWidth))
    }
}

private struct SourcesReadableWidth: ViewModifier {
    let maxWidth: CGFloat
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: horizontalSizeClass == .regular ? maxWidth : .infinity, alignment: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// The empty state of upstream's book source page, for pages whose first step is adding something.
struct SourcesEmptyView: View {
    let systemImage: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    let actionImage: String
    let actionIdentifier: String
    let action: () -> Void

    var body: some View {
        GeometryReader { proxy in
            // Scrolls only when large text needs more than the page.
            ScrollView {
                VStack(spacing: DSSpacing.xl) {
                    Image(systemName: systemImage)
                        .font(DSFont.fixed(size: 64))
                        .foregroundStyle(DSColor.textSecondary.opacity(0.35))
                        .accessibilityHidden(true)
                    Text(title)
                        .font(DSFont.title2.weight(.semibold))
                        .foregroundStyle(DSColor.textPrimary)
                    Text(subtitle)
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                    Button(action: action) {
                        Label(actionTitle, systemImage: actionImage)
                            .font(DSFont.headline)
                            .foregroundStyle(DSColor.textOnFixedFill)
                            .padding(.horizontal, 28)
                            .padding(.vertical, 13)
                            .background(DSColor.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(actionIdentifier)
                }
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// A page with nothing to show: an error with its retry, or no content.
struct SourcesUnavailableView: View {
    let title: LocalizedStringKey
    let systemImage: String
    var message: String?
    var retry: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).foregroundStyle(DSColor.textPrimary)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(DSColor.textSecondary)
            }
        } description: {
            if let message {
                Text(message).foregroundStyle(DSColor.textSecondary)
            }
        } actions: {
            if let retry {
                Button("Retry", action: retry)
                    .font(DSFont.subheadline)
                    .frame(minHeight: DSLayout.minimumTapTarget)
            }
        }
    }
}

/// The next page of a grid or card: its button, or why the last try failed and a retry.
struct SourcesLoadMore: View {
    let isLoading: Bool
    var error: String?
    let identifier: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.sm) {
            if let error {
                Text("Couldn’t load the next page")
                    .font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary)
                    .accessibilityIdentifier("opdsPaginationError")
                Text(error)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: action) {
                if isLoading {
                    HStack(spacing: DSSpacing.sm) {
                        ProgressView().controlSize(.small)
                        Text("Loading…")
                    }
                } else if error != nil {
                    Text("Retry")
                } else {
                    Text("Load More")
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(isLoading)
            .accessibilityIdentifier(identifier)
        }
        .frame(maxWidth: .infinity)
    }
}

/// `PublicLibraryBooksGrid`'s columns: as many covers as fit, one to a row at accessibility sizes.
struct SourcesBooksGrid<Content: View>: View {
    private let content: () -> Content
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var minimumWidth = SourcesLayout.minimumGridCoverWidth

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    private var columns: [GridItem] {
        textSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: minimumWidth), spacing: DSSpacing.lg, alignment: .top)]
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: DSSpacing.xl, content: content)
    }
}

/// `PublicLibraryBookCard`: the cover, two lines of title and one of author.
struct SourcesBookCard<Cover: View>: View {
    let title: String
    let author: String?
    let isOpening: Bool
    @ViewBuilder let cover: () -> Cover

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            cover()
                .overlay {
                    if isOpening {
                        ProgressView()
                            .controlSize(.large)
                            .padding(DSSpacing.md)
                            .background(.regularMaterial, in: Circle())
                    }
                }
                .padding(.bottom, DSSpacing.sm)
            Text(title)
                .font(DSFont.headline)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(2, reservesSpace: true)
            Text(author ?? "")
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1, reservesSpace: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// `OPDSFeedView`'s book row: the cover, then title, author and caption lines.
struct SourcesBookRow<Cover: View>: View {
    let title: String
    let author: String?
    let details: [String]
    /// Nil in a list, which draws its own disclosure mark.
    var isOpening: Bool?
    @ViewBuilder let cover: () -> Cover

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            cover()
                .frame(width: SourcesLayout.listCoverWidth, height: SourcesLayout.listCoverHeight)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2)
                if let author {
                    Text(author)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }
                ForEach(Array(details.enumerated()), id: \.offset) { _, detail in
                    Text(detail)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let isOpening {
                if isOpening {
                    ProgressView()
                } else {
                    SourcesDisclosureMark()
                }
            }
        }
        .contentShape(Rectangle())
    }
}

/// A feed's folder: a catalog page that opens another one.
struct SourcesFolderRow: View {
    let title: String
    let summary: String?

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            Image(systemName: "folder.fill")
                .foregroundStyle(DSColor.accent)
                .frame(width: SourcesLayout.folderSymbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(title)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2)
                if let summary {
                    Text(summary)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

struct SourcesDisclosureMark: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(DSFont.caption)
            .foregroundStyle(DSColor.textSecondary)
            .accessibilityHidden(true)
    }
}

/// A section's name as upstream's library root writes it (`LibrarySection`).
struct SourcesSectionTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(DSFont.title3.weight(.semibold))
            .foregroundStyle(DSColor.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Rows on one card, for the catalogs that scroll inside the library page.
struct SourcesRowsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVStack(spacing: 0, content: content)
            .padding(.horizontal, DSSpacing.lg)
            .interfaceCardSurface(in: RoundedRectangle(cornerRadius: DSRadius.xl, style: .continuous))
            .shadow(color: DSColor.shadow, radius: DSLayout.exploreCardShadowRadius, y: DSLayout.exploreCardShadowY)
    }
}

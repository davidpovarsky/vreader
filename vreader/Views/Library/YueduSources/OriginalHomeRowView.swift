// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Features/Explore/Home/HomeRowView.swift.
// Host changes: a card's long press offers the library's own menu, and a shelf keeps the
// accessibility identifiers the app's tests know it by.
import SwiftUI

/// What a section's name offers when long-pressed: the same edits as the editor, and its layout.
struct HomeSectionActions {
    let setLayout: (HomeSectionLayout) -> Void
    let hide: () -> Void
    /// Pushes the section's form.
    let openSettings: () -> Void
    /// Asks first.
    let delete: () -> Void
}

struct HomeRowView: View {
    let group: HomeSectionGroup
    /// The section came into view: what it shows loads.
    let load: () async -> Void
    /// Try again, after a failure.
    let retry: () async -> Void
    /// Opens all of the section; nil when it has no page.
    var showAll: (() -> Void)?
    let open: (HomeCardContent, [HomeCardContent]) -> Void
    let openLocation: (CollectionLocation) -> Void
    /// A list was tapped.
    var openCollection: (CollectionSummary) -> Void = { _ in }
    /// An article was tapped; none in the form's preview.
    var openArticle: (SubscriptionArticle) -> Void = { _ in }
    /// The header's long press; none in the form's preview.
    var actions: HomeSectionActions?
    var contextActions: ((HomeCardContent) -> AnyView)?
    var cardIdentifierPrefix: String?

    @Environment(\.colorSchemeContrast) private var contrast
    /// The colour band's colour, its first cover's, once that cover has drawn.
    @State private var bandCover: CoverTint.RGB?

    var body: some View {
        Group {
            // A loaded row with nothing in it takes no room.
            if group.state == .loaded, group.content.isEmpty {
                EmptyView()
            } else {
                VStack(alignment: .leading, spacing: drawsBand ? DSSpacing.lg : DSSpacing.md) {
                    header.homeRowControl()
                    stateContent
                }
                // The band's covers stand on its foot.
                .modifier(HomeBandGround(cover: bandCover, isActive: drawsBand))
            }
        }
        // Again when what it shows changes: a section keeps its identity as its source is chosen anew.
        .task(id: group.section) { await load() }
    }

    private var drawsBand: Bool { group.drawsColorBand }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        let label = HomeRowTitle(title: group.title, subtitle: group.subtitle, showsChevron: showAll != nil,
                                 bandLine: drawsBand ? HomeBandGround.line(for: bandCover).color : nil)
            .padding(.horizontal, DSSpacing.lg)
            // The band's white name on the band's colour when its long press lifts it out.
            .background(drawsBand ? HomeBandGround.ground(for: bandCover, contrast: contrast) : .clear,
                        ignoresSafeAreaEdges: [])

        if let showAll {
            Button(action: showAll) { label }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(yueduSourceLocalized("查看全部"))
                .accessibilityIdentifier("home.row.header.\(group.id)")
                .contextMenu { actionsMenu }
        } else {
            label
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home.row.header.\(group.id)")
                .contextMenu { actionsMenu }
        }
    }

    /// Also the header's VoiceOver actions: a context menu's items are offered there.
    @ViewBuilder
    private var actionsMenu: some View {
        if let actions { HomeSectionActionsMenu(section: group.section, actions: actions) }
    }

    // MARK: States

    @ViewBuilder
    private var stateContent: some View {
        switch group.state {
        case .idle, .loading:
            placeholder
        case .failed(let message):
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(message)
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(3)
                Button(homeText("Try Again")) { Task { await retry() } }
                    .buttonStyle(.bordered)
                    .homeRowControl()
                    .accessibilityIdentifier("home.row.retry.\(group.id)")
            }
            .padding(.horizontal, DSSpacing.lg)
        case .loaded:
            let content = group.content
            if !content.locations.isEmpty { locationChips(content.locations) }
            if !content.collections.isEmpty {
                HomeSectionLists(layout: group.section.layout, collections: content.collections, contents: content.lists,
                                 open: openCollection, openBook: open, openArticle: openArticle)
            }
            if !content.cards.isEmpty { cards(content.cards) }
            if !content.articles.isEmpty {
                HomeArticleCards(layout: group.section.layout, articles: content.articles, open: openArticle)
            }
        }
    }

    /// The section's layout with blank cards, so the page does not jump when the books arrive.
    private var placeholder: some View {
        Group {
            if group.section.drawsLists {
                HomeSectionLists(layout: group.section.layout, collections: group.loadingCards, open: { _ in })
            } else {
                HomeSectionCards(layout: group.section.layout, cards: (0..<6).map(HomeCardContent.placeholder), rowID: group.id,
                                 hasShowAll: showAll != nil, open: { _, _ in }, bandCover: drawsBand ? $bandCover : nil)
            }
        }
        // A skeleton: grey bars and blocks where the text and covers will be, no spinner.
        .redacted(reason: .placeholder)
        .scrollDisabled(true)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(homeText("Loading…"))
    }

    private func cards(_ cards: [HomeCardContent]) -> some View {
        HomeSectionCards(layout: group.section.layout, cards: cards, rowID: group.id, hasShowAll: showAll != nil, open: open,
                         contextActions: contextActions, cardIdentifierPrefix: cardIdentifierPrefix,
                         bandCover: drawsBand ? $bandCover : nil)
    }

    private func locationChips(_ locations: [CollectionLocation]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: DSSpacing.sm) {
                ForEach(locations, id: \.self) { location in
                    Button(location.title) { openLocation(location) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(drawsBand ? DSColor.textOnFixedFill : DSColor.textPrimary)
                        .homeRowControl()
                }
            }
        }
        .contentMargins(.horizontal, DSSpacing.lg, for: .scrollContent)
        .scrollIndicators(.hidden)
    }
}

// MARK: - Shared by every row

/// A section's name over its row, in the home's title style; a chevron when it leads to all of
/// it, and a line under it.
struct HomeRowTitle: View {
    let title: String
    var subtitle: String? = nil
    var showsChevron = false
    /// The colour band's header, on the cover's colour: the name and chevron white, the line this
    /// colour.
    var bandLine: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                Text(title)
                    .font(DSFont.title2.weight(.bold))
                    .foregroundStyle(bandLine == nil ? DSColor.textPrimary : DSColor.textOnFixedFill)
                if showsChevron {
                    Image(systemName: "chevron.forward")
                        .font(DSFont.title3.weight(.semibold))
                        .foregroundStyle(bandLine == nil ? DSColor.textTertiary : DSColor.textOnFixedFill)
                        .accessibilityHidden(true)
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(DSFont.footnote)
                    .foregroundStyle(bandLine ?? DSColor.textSecondary)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// A section's own edits: its layout, hiding it, its settings and deleting it.
struct HomeSectionActionsMenu: View {
    let section: HomeSection
    let actions: HomeSectionActions

    var body: some View {
        let layout = section.layout
        let choices = HomeLayoutStyle.choices(for: section.binding)
        if choices.count > 1 {
            Menu {
                Picker(yueduSourceLocalized("呈現方式"), selection: Binding(
                    get: { layout.style },
                    set: { actions.setLayout(HomeSectionLayout(style: $0)) })) {
                    ForEach(choices) { style in
                        Label(yueduSourceLocalized(style.titleKey), systemImage: style.symbol).tag(style)
                    }
                }
            } label: {
                Label(yueduSourceLocalized("呈現方式"), systemImage: "rectangle.3.group")
            }
        }
        Button(homeText("Hide"), systemImage: "eye.slash", action: actions.hide)
        Button(yueduSourceLocalized("設定"), systemImage: "slider.horizontal.3", action: actions.openSettings)
        Button(yueduSourceLocalized("刪除"), systemImage: "trash", role: .destructive, action: actions.delete)
    }
}

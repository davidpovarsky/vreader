// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookDetail/
// BookDetailComponents.swift (BookDetailAction, BookDetailScaffold, BookDetailCardIcon).
// Left out: the store card's embedding and header, a video's artwork under the bars and page
// tint, and everything before iOS 27.

import SwiftUI

// The detail pages are laid out as Apple Books' store lays out a book: the artwork, large, on a
// block of its own colour with the title and author under it and a panel that names the source
// and holds the two actions; then, on the page's own ground, the description, the chapter list
// and its information, each under a bold title, in grey text, with a hairline between sections.

/// Upstream's DSLayout, DSColor and DSAnimation values for a detail page.
enum BookDetailMetrics {
    static let coverWidth: CGFloat = 196
    static let coverHeight: CGFloat = 294
    static let coverShadow = Color.black.opacity(0.16)
    static let coverShadowRadius: CGFloat = 12
    static let coverShadowOffsetY: CGFloat = 6
    static let backdropTopExtension: CGFloat = 320
    static let sourcePanelOpacity: Double = 0.18
    static let sourcePanelRadius: CGFloat = 20
    static let sourcePanelInset: CGFloat = 16
    static let secondaryActionOpacity: Double = 0.28
    static let unavailableActionOpacity: Double = 0.45
    static let actionHeight: CGFloat = 46
    static let actionPressedOpacity: Double = 0.7
    static let primaryActionFill = Color.white
    static let primaryActionLabel = Color.black
    static let titleFade = Animation.easeOut(duration: 0.15)
}

/// One action button on a detail page.
struct BookDetailAction {
    var title: String
    var systemImage: String
    var isBusy = false
    var isEnabled = true
    var identifier: String
    var action: () -> Void
}

/// Scroll container, background and navigation chrome shared by the detail pages.
///
/// When the hero's actions scroll under the navigation bar, the book's title fades into the bar
/// and the primary action follows it as a compact button, so the primary action is never more
/// than one tap away without a bar permanently covering the chapter list.
struct BookDetailScaffold<Hero: View, Content: View, Actions: View>: View {
    let title: String
    let compactAction: BookDetailAction
    var onRefresh: (() async -> Void)?
    var hero: Hero
    var content: Content
    /// Trailing buttons in the navigation bar.
    var actions: Actions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether the hero has scrolled up under the navigation bar. Stored as the crossing itself,
    /// so a scroll does not re-run this page on every frame.
    @State private var heroScrolledAway = false
    /// Top edge of the visible scroll area (below the navigation bar), in global coordinates.
    @State private var visibleTop: CGFloat = 0

    init(title: String, compactAction: BookDetailAction, onRefresh: (() async -> Void)? = nil,
         @ViewBuilder hero: () -> Hero, @ViewBuilder content: () -> Content,
         @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.compactAction = compactAction
        self.onRefresh = onRefresh
        self.hero = hero()
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        ScrollView { stack }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minY + proxy.safeAreaInsets.top
            } action: { visibleTop = $0 }
            .modifier(BookDetailRefreshModifier(onRefresh: onRefresh))
            // The soft top edge would fade the cover's colour under the bar into a flat band. The
            // cover shows through while it is on screen; once it has scrolled away the edge
            // returns to keep the bar's title and button legible.
            .scrollEdgeEffectStyle(.soft, for: .all)
            .scrollEdgeEffectHidden(!heroScrolledAway, for: .top)
            .scrollIndicators(.hidden)
            // A white page, as Apple Books' store draws a book's.
            .background { DSColor.background.ignoresSafeArea() }
            .toolbarColorScheme(heroScrolledAway ? nil : .dark, for: .navigationBar)
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .hidesRootTabBar()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(DSFont.headline)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                        .opacity(heroScrolledAway ? 1 : 0)
                        .accessibilityHidden(!heroScrolledAway)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if heroScrolledAway {
                        Button(action: compactAction.action) {
                            Text(compactAction.title)
                                .font(DSFont.subheadline.weight(.semibold))
                                .foregroundStyle(DSColor.textPrimary)
                        }
                        .disabled(!compactAction.isEnabled || compactAction.isBusy)
                        .transition(.opacity)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) { actions }
            }
            .animation(reduceMotion ? nil : BookDetailMetrics.titleFade, value: heroScrolledAway)
    }

    private var stack: some View {
        VStack(spacing: DSSpacing.xl) {
            hero
                .onGeometryChange(for: Bool.self) { [visibleTop] proxy in
                    proxy.frame(in: .global).maxY < visibleTop
                } action: { heroScrolledAway = $0 }
            content
                .frame(maxWidth: .infinity)
        }
        .padding(.bottom, DSSpacing.xxl)
    }
}

private struct BookDetailRefreshModifier: ViewModifier {
    let onRefresh: (() async -> Void)?

    func body(content: Content) -> some View {
        if let onRefresh {
            content.refreshable { await onRefresh() }
        } else {
            content
        }
    }
}

/// A navigation-bar-sized icon button label.
struct BookDetailCardIcon: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.iconOnly)
            .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
            .contentShape(Rectangle())
    }
}

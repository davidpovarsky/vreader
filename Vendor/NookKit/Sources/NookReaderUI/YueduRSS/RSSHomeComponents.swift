// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/RSSListView.swift (components) — ReaderStore owns all data and extraction in this host.
import NookKit
import SwiftUI

struct RSSHomeCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            // Keeps its own systemBackground fill rather than DSColor.surface — that is
            // the card color this screen shipped with, and 分組卡片 off has to reproduce it.
            .interfaceCardSurface(fill: Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct RSSHomeSection<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let unreadCount: Int
    @Binding var isExpanded: Bool
    let content: Content

    init(
        title: String,
        unreadCount: Int,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.unreadCount = unreadCount
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(reduceMotion ? nil : DSAnimation.fast) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(title)
                        .font(DSFont.title3.weight(.bold))
                        .foregroundStyle(DSColor.textPrimary)

                    Spacer()

                    if !isExpanded && unreadCount > 0 {
                        Text(unreadCount.formatted())
                            .font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.textSecondary)
                    }

                    Image(systemName: "chevron.down")
                        .font(DSFont.fixed(size: 17, weight: .bold))
                        .foregroundStyle(DSColor.textPrimary)
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                RSSHomeCard {
                    VStack(spacing: 0) {
                        content
                    }
                }
            }
        }
    }
}

/// The page is a ScrollView, not a List, and a row's `swipeActions` open outside a List only
/// in a container marked `swipeActionsContainer()` (iOS 27). The `#if compiler` guard keeps
/// the iOS 27 API out of older toolchains: Swift 6.4 is the iOS 27 SDK's. `RSSHomeRowSwipe`
/// says the same of a row and must agree with it.
struct RSSHomeSwipeActionsContainer: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            content.swipeActionsContainer()
        } else {
            content
        }
        #else
        content
        #endif
    }
}

enum RSSHomeRowSwipe {
    /// Whether a row's swipe actions open (`RSSHomeSwipeActionsContainer`). Only then does
    /// VoiceOver offer them as the row's actions — on iOS 17.5 the rows had no custom actions
    /// at all, context menu and all — so where they do not open the rows add them as
    /// accessibility actions, and where they do, not again. Once the app requires iOS 27 the
    /// accessibility actions can go.
    static var opens: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return true }
        #endif
        return false
    }
}

/// A row's swipe action. Revealed in iOS 27's swipe container, a `Label` is read with its
/// symbol named after it too — 「編輯訂閱、編輯訂閱」 (iOS 27.0 simulator) — so the button
/// names itself once. A List's swipe buttons read once without it. It can go once the
/// container reads a `Label` once: `RSSHomeSwipeActionsUITests` finds each revealed button
/// by its exact label, so it passes without the override then.
struct RSSHomeRowAction: View {
    let title: String
    let systemImage: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Label(title, systemImage: systemImage)
        }
        .accessibilityLabel(title)
    }
}

struct RSSHomeDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 58)
    }
}

struct RSSHomeAddMenu: View {
    let isRefreshingAll: Bool
    let hasSources: Bool
    let onAddSource: () -> Void
    let onAddFolder: () -> Void
    /// Host: save one web page as an article.
    let onSaveLink: () -> Void
    let onRefresh: () -> Void
    let onImportOPML: () -> Void

    var body: some View {
        Menu {
            Button {
                onAddSource()
            } label: {
                Label(String(localized: "Add RSS Feed", bundle: .module), systemImage: "plus")
            }

            Button {
                onAddFolder()
            } label: {
                Label(String(localized: "New Folder", bundle: .module), systemImage: "folder.badge.plus")
            }

            Button {
                onSaveLink()
            } label: {
                Label(String(localized: "Save Web Article", bundle: .module), systemImage: "link")
            }

            Divider()

            Button {
                onImportOPML()
            } label: {
                Label(String(localized: "Import OPML", bundle: .module), systemImage: "square.and.arrow.down")
            }

            Divider()

            Button {
                onRefresh()
            } label: {
                Label(String(localized: "Refresh All Feeds", bundle: .module), systemImage: "arrow.clockwise")
            }
            .disabled(isRefreshingAll || !hasSources)
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel(String(localized: "Add or Import", bundle: .module))
    }
}

struct RSSHomeTopMenu: View {
    let hideReadFeeds: Bool
    let hasSources: Bool
    let hasUnreadArticles: Bool
    let onToggleHideRead: () -> Void
    let onMarkAllRead: () -> Void
    let onOrganize: () -> Void
    let onExportOPML: () -> Void
    let onSettings: () -> Void

    var body: some View {
        Menu {
            Button {
                onMarkAllRead()
            } label: {
                Label(String(localized: "Mark All as Read", bundle: .module), systemImage: "checkmark.circle")
            }
            .disabled(!hasUnreadArticles)

            Button {
                onToggleHideRead()
            } label: {
                Label(
                    hideReadFeeds ? String(localized: "Show Read Feeds", bundle: .module) : String(localized: "Hide Read Feeds", bundle: .module),
                    systemImage: hideReadFeeds ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
                )
            }

            Button {
                onOrganize()
            } label: {
                Label(String(localized: "Organize Feeds", bundle: .module), systemImage: "arrow.up.arrow.down")
            }
            .disabled(!hasSources)

            Divider()

            Button {
                onExportOPML()
            } label: {
                Label(String(localized: "Export OPML", bundle: .module), systemImage: "square.and.arrow.up")
            }
            .disabled(!hasSources)

            Divider()

            Button {
                onSettings()
            } label: {
                Label(String(localized: "Article reading", bundle: .module), systemImage: "gearshape")
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(String(localized: "More", bundle: .module))
    }
}

/// Host: the article settings. The app's own settings are not part of this package.
struct RSSSettingsContentView: View {
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            ArticleReaderSettingsView()
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            isPresented = false
                        } label: {
                            Label(String(localized: "Done", bundle: .module), systemImage: "checkmark")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel(String(localized: "Done", bundle: .module))
                    }
                }
        }
    }
}

extension RSSSmartFeedKind {
    var tintColor: Color {
        switch self {
        case .today:
            return .blue
        case .allUnread:
            return DSColor.accent
        case .starred:
            return .yellow
        }
    }
}

enum RSSMainFeedIcon {
    case source(Feed)
    case system(String, tint: Color)
}

struct RSSMainFeedFolderRow: View {
    let title: String
    let unreadCount: Int
    let isExpanded: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder")
                .font(DSFont.fixed(size: 20, weight: .semibold))
                .foregroundStyle(DSColor.accent)
                .frame(width: 32, height: 32)

            Text(title)
                .font(DSFont.body)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)

            Spacer()

            if !isExpanded && unreadCount > 0 {
                Text(unreadCount.formatted())
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
            }

            Image(systemName: "chevron.down")
                .font(DSFont.fixed(size: 13, weight: .bold))
                .foregroundStyle(DSColor.textSecondary)
                .rotationEffect(.degrees(isExpanded ? 0 : -90))
                .frame(width: 16)
        }
        .padding(.horizontal, 24)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct RSSMainFeedRow: View {
    let title: String
    let unreadCount: Int
    let icon: RSSMainFeedIcon
    var indent: CGFloat = 0

    var body: some View {
        HStack(spacing: 10) {
            iconView

            Text(title)
                .font(DSFont.body)
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)

            Spacer()

            if unreadCount > 0 {
                Text(unreadCount.formatted())
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
            }
        }
        .padding(.leading, 24 + indent)
        .padding(.trailing, 24)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .source(let source):
            RSSFaviconView(source: source, size: 26)
                .frame(width: 32, height: 32)
        case .system(let imageName, let tint):
            Image(systemName: imageName)
                .font(DSFont.fixed(size: 24, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
        }
    }
}

struct RSSRefreshProgressBar: View {
    /// Nil while ReaderStore refreshes everything: it reports no count then.
    let progress: RSSRefreshProgress?

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(progress.map { String(format: String(localized: "Refreshed %d / %d", bundle: .module), $0.completed, $0.total) }
                ?? String(localized: "Refreshing feeds…", bundle: .module))
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

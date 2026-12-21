// Adapted from NookiOS/RootView.swift, 1441-1680 at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
import NookKit
import SwiftUI

// MARK: - Home tab

/// The default tab: a segmented Unread / Today / All filter over the article
/// list, with inline search. The tab item carries the unread badge.
struct HomeTab: View {
    @Bindable var store: ReaderStore
    @Binding var filter: SmartSource
    /// Host: owned by the workspace, so a reader open on iPad stays open when the window narrows.
    @Binding var pushed: Article?
    let onExitToLibrary: () -> Void

    private let filters: [SmartSource] = [.unread, .today, .all]

    /// Width of the tab's content (≈ the nav bar), captured so the principal
    /// segmented control can be given an explicit width — a principal toolbar item
    /// only gets its intrinsic size, so maxWidth:.infinity can't stretch it.
    @State private var contentWidth: CGFloat = 0

    /// Short labels for the nav-bar segmented control — "All Articles" is too wide
    /// there, so it shows as "All". The unread count is shown separately as a
    /// badge (see `segmentBadge`), not inline.
    private func segmentTitle(_ source: SmartSource) -> String {
        source == .all ? String(localized: "All", bundle: .module) : source.title
    }

    /// The unread count to badge on the Unread segment (nil when zero or for
    /// other segments) — rendered as a number chip when focused, a dot otherwise.
    private func segmentBadge(_ source: SmartSource) -> Int? {
        guard source == .unread else { return nil }
        let count = store.count(for: .unread)
        return count > 0 ? count : nil
    }

    var body: some View {
        NavigationStack {
            Group {
                // Host: the workspace mounts this shell only once storage is open.
                if store.isStorageConfigured {
                    // The segmented filter lives in the navigation bar itself (no
                    // separate strip, no redundant title). Search is the full native
                    // search bar, revealed on demand by the toolbar button
                    // (ReaderPushingList's CompactSearchButton) — not an always-
                    // visible row, and not a cramped custom field.
                    ReaderPushingList(store: store, pushed: $pushed, onShowAllArticles: { filter = .all })
                        .navigationBarTitleDisplayMode(.inline)
                        .background(
                            GeometryReader { geo in
                                Color.clear
                                    .onChange(of: geo.size.width, initial: true) { _, w in contentWidth = w }
                            }
                        )
                        .toolbar {
                            LibraryExitItem(action: onExitToLibrary)
                            ToolbarItem(placement: .principal) {
                                // A custom segmented control: tap a segment to switch
                                // category; tap the active one again to flip its sort
                                // order (saved per category). Native-looking (sliding
                                // capsule), like the reader's custom bottom bar.
                                SortableSegmentedControl(
                                    sources: filters,
                                    selection: $filter,
                                    title: segmentTitle,
                                    badge: segmentBadge,
                                    sortImage: { store.sortOrder(for: $0).systemImage },
                                    sortValue: {
                                        store.sortOrder(for: $0) == .newest
                                            ? String(localized: "Newest first", bundle: .module)
                                            : String(localized: "Oldest first", bundle: .module)
                                    },
                                    onReselect: { store.toggleSortOrder(for: $0) }
                                )
                                // Principal items only get their intrinsic size, so
                                // give an explicit width: the full content width
                                // minus room for the trailing search button and, in
                                // this host, the leading way back to the library, so the
                                // control stretches across to it.
                                .frame(width: max(240, contentWidth - 144))
                            }
                        }
                }
            }
        }
    }
}

/// A segmented control where tapping the already-selected segment re-fires
/// `onReselect` (used to flip the sort order) and shows a sort-direction glyph on
/// the active segment. Styled like a native segmented control — a track capsule
/// with a sliding highlight — so it fits the nav bar.
private struct SortableSegmentedControl: View {
    let sources: [SmartSource]
    @Binding var selection: SmartSource
    var title: (SmartSource) -> String
    var badge: (SmartSource) -> Int?
    var sortImage: (SmartSource) -> String
    var sortValue: (SmartSource) -> String
    var onReselect: (SmartSource) -> Void

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Track/highlight height — matched to the adjacent nav-bar toolbar button.
    private let visualHeight: CGFloat = 44

    private var slide: Animation? {
        reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.18)
    }

    var body: some View {
        ZStack {
            Capsule(style: .continuous).fill(Color(.tertiarySystemFill).opacity(0.55))

            // A single, always-present Liquid Glass pill that slides to the
            // selected segment (offset only). Per the review this is simpler and
            // more robust in a toolbar than glassEffectID/matchedGeometry, and as a
            // separate layer below the labels it never washes out the text.
            // Host: the offset below is already in physical left-to-right space.
            GeometryReader { proxy in
                let count = max(1, sources.count)
                let segmentWidth = proxy.size.width / CGFloat(count)
                let logical = sources.firstIndex(of: selection) ?? 0
                let visual = layoutDirection == .leftToRight ? logical : count - 1 - logical
                pill
                    .frame(width: segmentWidth, height: visualHeight)
                    .offset(x: CGFloat(visual) * segmentWidth)
                    .animation(slide, value: selection)
                    .allowsHitTesting(false)
            }
            .environment(\.layoutDirection, .leftToRight)

            HStack(spacing: 0) {
                ForEach(sources) { source in
                    segment(source)
                }
            }
        }
        .frame(height: visualHeight)
    }

    @ViewBuilder
    private var pill: some View {
        if #available(iOS 26, *) {
            // Decorative (non-interactive) → .regular, not .interactive().
            Color.clear.glassEffect(.regular, in: .capsule)
        } else {
            Capsule(style: .continuous)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
        }
    }

    @ViewBuilder
    private func segment(_ source: SmartSource) -> some View {
        let selected = source == selection
        Button {
            if selected {
                onReselect(source)
            } else {
                withAnimation(slide) { selection = source }
            }
        } label: {
            HStack(spacing: 4) {
                // Unfocused: a small dot inline before the label — a natural,
                // consistent gap (not pinned far off at the edge), vertically
                // centered. The focused count is a chip overlay instead (below).
                if badge(source) != nil, !selected {
                    Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                }
                Text(title(source))
                    .lineLimit(1)
                if selected {
                    Image(systemName: sortImage(source))
                        .font(.caption2.weight(.bold))
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            // Match the native segmented control: a light weight/contrast step,
            // semantic colors (adapt to light/dark), never a fixed white/accent.
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.6))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Focused: the count as a chip pinned to the top-leading corner (out of
            // the centered label's way). It's centered within a fixed-width slot so
            // a single digit sits at the same center as "99+" (stable anchor).
            .overlay(alignment: .topLeading) {
                if let count = badge(source), selected {
                    UnreadCountChip(count: count)
                        .frame(width: 30)
                        .padding(.leading, 2)
                        .padding(.top, 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title(source)))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(selected ? Text(sortValue(source)) : Text("", bundle: .module))
        .accessibilityHint(selected ? Text("Double-tap to change the sort order", bundle: .module) : Text("", bundle: .module))
    }
}

/// The focused segment's unread-count chip (a small accent capsule with the
/// number). Sized to its content; the caller centers it in a fixed-width slot so
/// a single digit and "99+" share the same center.
private struct UnreadCountChip: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 10, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.accentColor))
            .fixedSize()
    }
}

// MARK: - Starred tab

struct StarredTab: View {
    let store: ReaderStore
    let onExitToLibrary: () -> Void
    @State private var pushed: Article?

    var body: some View {
        NavigationStack {
            ReaderPushingList(store: store, pushed: $pushed)
                .toolbar { LibraryExitItem(action: onExitToLibrary) }
        }
    }
}

// MARK: - Feeds tab

/// The library: an "All Articles" row, ungrouped feeds, and folders as

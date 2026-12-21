// Adapted from NookiOS/OPMLImportView.swift at 29def665f25b265ea896926a4702b9120540e5c8.
// MIT, see Vendor/NookKit/LICENSE.
import NookKit
import SwiftUI
import UniformTypeIdentifiers

struct OPMLImportRequest: Identifiable {
    let id = UUID()
    let feeds: [OPMLFeed]
}

/// An import preview: pick which OPML feeds to bring in before merging.
/// Feeds already subscribed are shown disabled and unchecked by default.
struct OPMLImportView: View {
    let feeds: [OPMLFeed]
    let existingKeys: Set<String>
    var onImport: ([OPMLFeed]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<OPMLFeed.ID>

    init(feeds: [OPMLFeed], existingKeys: Set<String>, onImport: @escaping ([OPMLFeed]) -> Void) {
        self.feeds = feeds
        self.existingKeys = existingKeys
        self.onImport = onImport
        let isNew: (OPMLFeed) -> Bool = { feed in
            !(existingKeys.contains(feed.feedURL.feedIdentityKey)
                || (feed.siteURL.map { existingKeys.contains($0.feedIdentityKey) } ?? false))
        }
        _selection = State(initialValue: Set(feeds.filter(isNew).map(\.id)))
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groupedFeeds, id: \.category) { group in
                    Section(group.category ?? String(localized: "Ungrouped", bundle: .module)) {
                        ForEach(group.feeds) { feed in
                            row(feed)
                        }
                    }
                }
            }
            .navigationTitle(Text("Import Feeds", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(allSelected ? String(localized: "Deselect All", bundle: .module) : String(localized: "Select All", bundle: .module)) {
                        selection = allSelected ? [] : Set(feeds.filter { !isExisting($0) }.map(\.id))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Import \(selection.count)", bundle: .module)) {
                        onImport(feeds.filter { selection.contains($0.id) })
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }

    private func row(_ feed: OPMLFeed) -> some View {
        let existing = isExisting(feed)
        return Button {
            if selection.contains(feed.id) {
                selection.remove(feed.id)
            } else {
                selection.insert(feed.id)
            }
        } label: {
            HStack {
                Image(systemName: selection.contains(feed.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selection.contains(feed.id) ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(feed.title).foregroundStyle(.primary)
                    Text(feed.feedURL.absoluteString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if existing {
                    Text("Added", bundle: .module).font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .disabled(existing)
    }

    private func isExisting(_ feed: OPMLFeed) -> Bool {
        existingKeys.contains(feed.feedURL.feedIdentityKey)
            || (feed.siteURL.map { existingKeys.contains($0.feedIdentityKey) } ?? false)
    }

    private var allSelected: Bool { feeds.allSatisfy { isExisting($0) || selection.contains($0.id) } }

    private var groupedFeeds: [(category: String?, feeds: [OPMLFeed])] {
        var order: [String?] = []
        var map: [String?: [OPMLFeed]] = [:]
        for feed in feeds {
            if map[feed.category] == nil { order.append(feed.category) }
            map[feed.category, default: []].append(feed)
        }
        return order.map { ($0, map[$0] ?? []) }
    }
}

// RootView.RegularShell OPML flow, shared by the sidebar and FeedsTab.
struct OPMLImporter: ViewModifier {
    let store: ReaderStore
    @Binding var importing: Bool
    @State private var preview: OPMLImportRequest?
    @State private var failure: String?

    private nonisolated static func isWebURL(_ url: URL) -> Bool {
        RSSFeedService.isFetchableWebURL(url) && url.user == nil && url.password == nil
    }

    /// Host: the same HTTP(S) boundary as following a site, for every interface.
    static func isImportable(_ feed: OPMLFeed) -> Bool {
        isWebURL(feed.feedURL) && (feed.siteURL.map(isWebURL) ?? true)
    }

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $importing, allowedContentTypes: [.opml, .xml]) { result in
                switch result {
                case .success(let url):
                    // Apply the same HTTP(S) boundary as Follow a Site before
                    // previewing or persisting any URL from an external outline.
                    let candidates = store.parseOPML(at: url).filter(Self.isImportable)
                    if candidates.isEmpty {
                        failure = store.errorMessage ?? String(localized: "No feeds found in the OPML file.", bundle: .module)
                        // Shown here, so the workspace must not show it a second time.
                        store.errorMessage = nil
                    } else {
                        preview = OPMLImportRequest(feeds: candidates)
                    }
                case .failure(let error):
                    failure = error.localizedDescription
                }
            }
            .sheet(item: $preview) { request in
                OPMLImportView(
                    feeds: request.feeds,
                    existingKeys: Set(store.feeds.flatMap { [$0.feedURL.feedIdentityKey, $0.siteURL.feedIdentityKey] })
                ) { selected in
                    store.importFeeds(selected)
                }
            }
            .alert(String(localized: "Import OPML", bundle: .module), isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) {
                Button(String(localized: "OK", bundle: .module), role: .cancel) {}
            } message: { Text(failure ?? "") }
    }
}

/// RootView.RegularShell / SettingsView export flow, shared by the sidebar and Settings.
struct OPMLExporter: ViewModifier {
    let store: ReaderStore
    @Binding var exporting: Bool

    func body(content: Content) -> some View {
        content.fileExporter(
            isPresented: $exporting,
            document: OPMLDocument(feeds: exporting ? store.exportableFeeds : []),
            contentType: .opml,
            defaultFilename: "\(NookHostApp.displayName) Subscriptions.opml"
        ) { result in
            if case .failure(let error) = result, (error as? CocoaError)?.code == .userCancelled { return }
            store.handleOPMLExport(result)
        }
    }
}

// NookiOS/RootView.swift, 512–608. Use the existing package accent.
struct ImportProgressBanner: View {
    let store: ReaderStore

    private static let accent = Color("AccentColor", bundle: .module)

    var body: some View {
        // Observe the store ONLY here, in the leaf.
        let progress = store.importProgress
        let isActive = progress != nil

        ZStack {
            if let progress {
                pill(completed: progress.completed, total: progress.total)
                    .transition(
                        .move(edge: .top)
                            .combined(with: .scale(scale: 0.85, anchor: .top))
                            .combined(with: .opacity)
                    )
            }
        }
        .frame(maxWidth: .infinity)
        // The store mutates `importProgress` with no animation of its own, so the
        // leaf supplies one. Keyed on presence only: the count updates re-render
        // in place without re-triggering the slide.
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: isActive)
        // A single light tap as the banner arrives (and departs), matching the
        // tab bar's non-selection impact feedback.
        .sensoryFeedback(.impact(weight: .light), trigger: isActive)
    }

    private func pill(completed: Int, total: Int) -> some View {
        let fraction = total > 0 ? Double(completed) / Double(total) : 0
        return GlassBarContainer {
            HStack(spacing: 10) {
                ImportRing(fraction: fraction, tint: Self.accent)
                Text("Importing feeds", bundle: .module)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text("\(completed)/\(total)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .importPillGlass()
        }
        .padding(.top, 6)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Importing feeds", bundle: .module))
        .accessibilityValue(Text("\(completed) of \(total)", bundle: .module))
    }
}

/// A determinate accent ring around a small tray glyph — the progress readout
/// and the app's import mark in one compact 22pt element. Hand-drawn from a
/// trimmed `Circle` because iOS's built-in circular `ProgressView` style is
/// indeterminate and ignores `value:`/`total:`.
private struct ImportRing: View {
    var fraction: Double
    var tint: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(0.03, min(1, fraction)))
                .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.25), value: fraction)
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(tint)
        }
        .frame(width: 22, height: 22)
    }
}

private extension View {
    /// A non-interactive, faintly Nook-tinted Liquid Glass capsule for a status
    /// pill on iOS 26; before 26 the same regular-material + hairline-stroke
    /// capsule that the app's `glassCapsule()` falls back to. Non-interactive on
    /// purpose: this is a readout, not a control, so it omits `.interactive()`.
    @ViewBuilder
    func importPillGlass() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(Color("AccentColor", bundle: .module).opacity(0.14)), in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        }
    }
}

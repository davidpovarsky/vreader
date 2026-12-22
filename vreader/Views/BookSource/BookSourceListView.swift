// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookSource/
// BookSourceListView.swift, with BookSourceAddFlow.swift's "+" menu and paste.
// Left out: validation, login, variables, importing from an address and the disclaimer. Host: the
// rows are a SwiftUI List, as every source is already a live SwiftData object, and the toolbar
// keeps the host's book search.

import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Manages the user's book sources. Always pushed: it has no navigation stack of its own.
struct BookSourceListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\BookSource.customOrder), SortDescriptor(\BookSource.sourceName)])
    private var sources: [BookSource]
    @StateObject private var expansion = BookSourceGroupExpansionStore()
    @AppStorage("vreader.yuedu.bookSources.grouped") private var grouped = true

    @State private var searchText = ""
    @State private var selectedIDs = Set<PersistentIdentifier>()

    @State private var editor: EditorPresentation?
    @State private var infoSource: BookSource?
    @State private var searched: BookSourceSearchRoute?
    @State private var groupPick: GroupPick?
    @State private var export: ExportFile?
    @State private var isShowingLegadoImporter = false

    @State private var groupNaming: BookSourceRowGroup?
    @State private var groupNameText = ""
    @State private var deletingGroup: BookSourceRowGroup?
    @State private var pastedText: PastedSources?
    @State private var showDeleteConfirm = false
    @State private var showGroupByDomainConfirm = false
    @State private var importMessage: String?
    @State private var notice: Notice?

    /// What the editor opens on, carried by the sheet's item so it never shows the last choice.
    private struct EditorPresentation: Identifiable {
        let id = UUID()
        let source: BookSource?
    }

    private struct ExportFile: Identifiable {
        let id = UUID()
        let url: URL
    }

    /// Sources read from the clipboard, written only once the reader confirms.
    private struct PastedSources {
        let data: Data
        let count: Int
    }

    private struct Notice {
        let isError: Bool
        let text: String
    }

    /// Frozen when its menu row was tapped, so the sheet acts on what the reader saw.
    private struct GroupPick: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let sources: [BookSource]
        /// The group these sources leave; empty when they only join one.
        let leaving: String
        let excluded: Set<String>
        let defaultGroupTitle: String?
        let allowsNewGroup: Bool
        var leavableGroups: [String] = []
    }

    private var manager: BookSourceManager { BookSourceManager(context: modelContext) }

    private var trimmedSearch: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var visibleSources: [BookSource] {
        let query = trimmedSearch
        guard !query.isEmpty else { return sources }
        return sources.filter {
            $0.sourceName.localizedStandardContains(query) || $0.sourceURL.localizedStandardContains(query)
                || $0.sourceGroup?.localizedStandardContains(query) == true
        }
    }

    private var selectedSources: [BookSource] {
        visibleSources.filter { selectedIDs.contains($0.persistentModelID) }
    }

    var body: some View {
        page
            .sheet(item: $editor) { presentation in
                BookSourceEditView(source: presentation.source) { draft in
                    let failure = manager.save(draft, editing: presentation.source)
                    if failure == nil { editor = nil }
                    return failure
                } onCancel: {
                    editor = nil
                }
                .sourcesReadableWidth(SourcesLayout.readableExpandedWidth)
            }
            .sheet(item: $infoSource) { BookSourceInfoSheet(source: $0) }
            .sheet(item: $groupPick) { pick in
                BookSourceGroupPickerSheet(
                    title: pick.title, subtitle: pick.subtitle,
                    candidates: BookSourceGroups.counts(of: sources, excluding: pick.excluded),
                    excluded: pick.excluded, defaultGroupTitle: pick.defaultGroupTitle,
                    allowsNewGroup: pick.allowsNewGroup, leavableGroups: pick.leavableGroups,
                    onLeave: { group in perform { try manager.replaceGroup(group, with: "", for: pick.sources) } },
                    onSelect: { name in perform { try manager.replaceGroup(pick.leaving, with: name, for: pick.sources) } }
                )
            }
            .sheet(item: $export) { file in
                ShareActivityView(activityItems: [file.url])
                    .ignoresSafeArea()
                    .onDisappear { try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent()) }
            }
            .modifier(Alerts(list: self))
    }

    private var page: some View {
        VStack(spacing: 0) {
            if sources.isEmpty {
                emptyView
            } else {
                sourceList
            }
            Divider()
            bottomToolbar
        }
        .sourcesReadableWidth(SourcesLayout.readableWideWidth)
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .tint(DSColor.accent)
        .navigationTitle("Book Sources")
        .toolbarTitleDisplayMode(.inline)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search sources")
        .keepsBarWhileSearching()
        .onChange(of: searchText) { selectedIDs.removeAll() }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                addMenu
                Button {
                    if let first = sources.first(where: \.enabled) { searched = BookSourceSearchRoute(source: first) }
                } label: {
                    Label("Search books", systemImage: "magnifyingglass")
                }
                .accessibilityIdentifier("bookSourceSearch")
                .disabled(!sources.contains(where: \.enabled))
                moreMenu
            }
        }
        .navigationDestination(item: $searched) { BookSourceSearchView(route: $0) }
    }

    // MARK: Toolbar

    /// "+": reachable whether or not there are sources.
    private var addMenu: some View {
        Menu {
            Button { editor = EditorPresentation(source: nil) } label: {
                Label("Add Source", systemImage: "square.and.pencil")
            }
            .accessibilityIdentifier("bookSourceCreate")
            Button { isShowingLegadoImporter = true } label: {
                Label("Import Legado sources", systemImage: "doc.badge.plus")
            }
            .accessibilityIdentifier("bookSourceImportMenu")
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Add source")
        .accessibilityIdentifier("bookSourceAdd")
    }

    private var moreMenu: some View {
        Menu {
            Button { perform { try manager.setEnabled(true, for: sources) } } label: {
                Label(sourcesText("Enable all"), systemImage: "checkmark.circle")
            }
            .disabled(sources.isEmpty)
            Button { perform { try manager.setEnabled(false, for: sources) } } label: {
                Label(sourcesText("Disable all"), systemImage: "xmark.circle")
            }
            .disabled(sources.isEmpty)
            Divider()
            Menu {
                if !selectedSources.isEmpty {
                    Button { share(selectedSources, named: sourcesText("Selected sources")) } label: {
                        Label(sourcesText("Export selected"), systemImage: "square.and.arrow.up")
                    }
                }
                Button { share(sources, named: sourcesText("All sources")) } label: {
                    Label(sourcesText("Export all"), systemImage: "square.and.arrow.up.on.square")
                }
                Divider()
                Button { copy(selectedSources) } label: {
                    Label(sourcesText("Copy selected"), systemImage: "doc.on.doc")
                }
                .disabled(selectedSources.isEmpty)
                Button { copy(sources) } label: {
                    Label(sourcesText("Copy all"), systemImage: "doc.on.doc.fill")
                }
            } label: {
                Label(sourcesText("Export"), systemImage: "square.and.arrow.up")
            }
            .disabled(sources.isEmpty)
            Divider()
            Button { showGroupByDomainConfirm = true } label: {
                Label(sourcesText("Group by site"), systemImage: "globe")
            }
            .disabled(sources.isEmpty)
            Button(action: pasteSources) {
                Label(sourcesText("Paste sources"), systemImage: "doc.on.clipboard")
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("bookSourceMore")
    }

    // MARK: List

    private var emptyView: some View {
        GeometryReader { proxy in
            // Scrolls only when large text needs more than the page.
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "books.vertical.circle")
                        .font(DSFont.fixed(size: 64))
                        .foregroundStyle(DSColor.textSecondary.opacity(0.35))
                        .accessibilityHidden(true)
                    Text("No Book Sources")
                        .font(DSFont.title2.weight(.semibold))
                        .foregroundStyle(DSColor.textPrimary)
                    Text("Use + to add a source or import a Legado JSON file.")
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                    Button { isShowingLegadoImporter = true } label: {
                        Label("Import Legado JSON", systemImage: "square.and.arrow.down")
                            .font(DSFont.headline)
                            .foregroundStyle(DSColor.textOnFixedFill)
                            .padding(.horizontal, 28)
                            .padding(.vertical, 13)
                            .background(DSColor.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bookSourceLegadoImport")
                }
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var sourceList: some View {
        let visible = visibleSources
        return List {
            BookSourceListHeader(enabled: sources.count(where: \.enabled), searchable: sources.count(where: \.canBeSearched),
                                 total: sources.count, grouped: $grouped)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            // A search reads across the groups, as upstream's does.
            if grouped && trimmedSearch.isEmpty {
                ForEach(BookSourceRowGroup.groups(of: visible)) { group in
                    BookSourceGroupHeaderRow(group: group, expanded: expansion.isExpanded(group.id), actions: groupActions)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .sourcesSectionSurface()
                    if expansion.isExpanded(group.id) {
                        rows(group.sources) { _ in .leaving(group.storedName) }
                    }
                }
            } else {
                rows(visible) { source in
                    let names = BookSourceGroups.names(in: source.sourceGroup)
                    return names.count > 1 ? .several(names) : .leaving(names.first ?? "")
                }
            }
        }
        .overlay {
            if visible.isEmpty { ContentUnavailableView.search(text: searchText) }
        }
        .listStyle(.plain)
        .sourcesPageSurface()
        .accessibilityIdentifier("bookSourceList")
    }

    private func rows(_ sources: [BookSource], scope: @escaping (BookSource) -> BookSourceRowGroupScope) -> some View {
        ForEach(sources) { source in
            BookSourceRow(source: source, isSelected: selectedIDs.contains(source.persistentModelID),
                          groupScope: scope(source), actions: rowActions)
                .listRowInsets(EdgeInsets())
        }
        .onDelete { offsets in delete(offsets.map { sources[$0] }) }
        .sourcesSectionSurface()
    }

    // MARK: Bottom toolbar

    /// Every count and action here is scoped to what the page shows.
    private var bottomToolbar: some View {
        let pageIDs = Set(visibleSources.map(\.persistentModelID))
        let selected = selectedIDs.intersection(pageIDs).count
        let isFull = !pageIDs.isEmpty && selected == pageIDs.count
        return HStack(spacing: 0) {
            Button {
                if isFull { selectedIDs.subtract(pageIDs) } else { selectedIDs.formUnion(pageIDs) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isFull ? "checkmark.square.fill" : "square")
                        .font(DSFont.fixed(size: 18))
                        .foregroundStyle(isFull ? DSColor.accent : Color(uiColor: .systemGray3))
                        .accessibilityHidden(true)
                    Text("Select All (\(selected)/\(pageIDs.count))")
                        .font(DSFont.fixed(size: 13))
                        .foregroundStyle(DSColor.textPrimary)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, 16)
            .accessibilityLabel("Select All")
            .accessibilityValue("\(selected)/\(pageIDs.count)")

            Spacer()

            Button { selectedIDs.formSymmetricDifference(pageIDs) } label: {
                Text("Invert").modifier(BarButtonLabel(color: DSColor.textPrimary))
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 10)

            Button { showDeleteConfirm = true } label: {
                Text("Delete").modifier(BarButtonLabel(color: selected == 0 ? .secondary : .red))
            }
            .buttonStyle(.plain)
            .disabled(selected == 0)

            Spacer().frame(width: 10)

            Menu {
                Button { perform { try manager.setEnabled(true, for: selectedSources) } } label: {
                    Label("Enable Selected", systemImage: "checkmark.circle")
                }
                Button { perform { try manager.setEnabled(false, for: selectedSources) } } label: {
                    Label("Disable Selected", systemImage: "xmark.circle")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(DSFont.toolbarIcon)
                    .foregroundStyle(DSColor.textSecondary)
                    .rotationEffect(.degrees(90))
                    .frame(minWidth: DSLayout.minimumTapTarget, minHeight: DSLayout.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .disabled(selected == 0)
            .accessibilityLabel("More")
        }
        .padding(.vertical, 8)
        .background(.bar)
        .disabled(sources.isEmpty)
    }

    private struct BarButtonLabel: ViewModifier {
        let color: Color

        func body(content: Content) -> some View {
            content
                .font(DSFont.fixed(size: 13))
                .foregroundStyle(color)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Color(uiColor: .systemGray5))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    // MARK: Actions

    private var rowActions: BookSourceRowActions {
        BookSourceRowActions(
            toggleSelection: { selectedIDs.formSymmetricDifference([$0.persistentModelID]) },
            toggleEnabled: { source in perform { try manager.setEnabled(!source.enabled, for: [source]) } },
            showInfo: { infoSource = $0 },
            search: { searched = BookSourceSearchRoute(source: $0) },
            edit: { editor = EditorPresentation(source: $0) },
            copyJSON: { copy([$0]) },
            export: { share([$0], named: $0.sourceName) },
            pickGroup: pickGroup,
            moveToTop: { source in perform { try manager.move(source, toTop: true, among: sources) } },
            moveToBottom: { source in perform { try manager.move(source, toTop: false, among: sources) } },
            delete: { delete([$0]) }
        )
    }

    private var groupActions: BookSourceGroupActions {
        BookSourceGroupActions(
            toggleExpansion: { expansion.toggle($0.id) },
            rename: { group in
                // The sources with no group have no stored name to start from.
                groupNameText = group.storedName
                groupNaming = group
            },
            pickMergeTarget: { group in
                groupPick = GroupPick(
                    title: sourcesText("Merge into another group"), subtitle: group.name, sources: group.sources,
                    leaving: group.storedName, excluded: [group.storedName],
                    defaultGroupTitle: group.storedName.isEmpty ? nil : BookSourceGroups.defaultName, allowsNewGroup: false)
            },
            setEnabled: { group, enabled in perform { try manager.setEnabled(enabled, for: group.sources) } },
            select: { selectedIDs.formUnion($0.sources.map(\.persistentModelID)) },
            copyToPasteboard: { copy($0.sources) },
            export: { share($0.sources, named: $0.name) },
            delete: { deletingGroup = $0 }
        )
    }

    private func pickGroup(_ source: BookSource, scope: BookSourceRowGroupScope) {
        switch scope {
        case .leaving(let group):
            groupPick = GroupPick(
                title: sourcesText("Move to group"), subtitle: source.sourceName, sources: [source], leaving: group,
                excluded: [group], defaultGroupTitle: group.isEmpty ? nil : sourcesText("Remove from group"),
                allowsNewGroup: true)
        case .several(let groups):
            groupPick = GroupPick(
                title: sourcesText("Add to group"), subtitle: source.sourceName, sources: [source], leaving: "",
                excluded: Set(groups), defaultGroupTitle: nil, allowsNewGroup: true, leavableGroups: groups)
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { notice = Notice(isError: true, text: error.localizedDescription) }
    }

    private func delete(_ entries: [BookSource]) {
        let ids = entries.map(\.persistentModelID)
        perform {
            try manager.delete(entries)
            selectedIDs.subtract(ids)
        }
    }

    private func share(_ entries: [BookSource], named name: String) {
        perform { export = ExportFile(url: try BookSourceManager.exportFile(of: entries, named: name)) }
    }

    private func copy(_ entries: [BookSource]) {
        perform {
            UIPasteboard.general.string = try BookSourceManager.exportText(of: entries)
            notice = Notice(isError: false, text: sourcesText("Copied sources: \(entries.count)"))
        }
    }

    private func pasteSources() {
        guard let text = UIPasteboard.general.string, let data = text.data(using: .utf8),
              let found = try? LegadoImporter.importSources(from: data), !found.isEmpty else {
            notice = Notice(isError: true, text: sourcesText("The clipboard holds no Legado sources."))
            return
        }
        pastedText = PastedSources(data: data, count: found.count)
    }

    private func importSources(_ data: Data) {
        do {
            let count = try manager.add(LegadoImporter.importSources(from: data))
            importMessage = String(localized: "Imported \(count) source(s).")
        } catch {
            importMessage = String(localized: "Import failed: \(error.localizedDescription)")
        }
    }

    private func importFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                importMessage = String(localized: "Could not read file.")
                return
            }
            importSources(data)
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled { importMessage = error.localizedDescription }
        }
    }

    // MARK: Alerts

    private static func shows<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    /// The page's questions and outcomes, apart from its body so each stays quick to compile.
    private struct Alerts: ViewModifier {
        let list: BookSourceListView

        func body(content: Content) -> some View {
            content
                .modifier(Questions(list: list))
                .fileImporter(isPresented: list.$isShowingLegadoImporter, allowedContentTypes: [.json],
                              allowsMultipleSelection: false, onCompletion: list.importFile)
                .alert("Import Result", isPresented: BookSourceListView.shows(list.$importMessage)) {
                    Button("OK") {}
                } message: {
                    Text(list.importMessage ?? "")
                }
                .alert(list.notice?.isError == true ? sourcesText("Couldn’t complete the action") : sourcesText("Done"),
                       isPresented: BookSourceListView.shows(list.$notice)) {
                    Button("OK") {}
                } message: {
                    Text(list.notice?.text ?? "")
                }
        }
    }

    private struct Questions: ViewModifier {
        let list: BookSourceListView

        func body(content: Content) -> some View {
            content
                .alert("Delete selected sources?", isPresented: list.$showDeleteConfirm) {
                    Button("Cancel", role: .cancel) {}
                    Button("Delete", role: .destructive) { list.delete(list.selectedSources) }
                }
                .alert(sourcesText("Group by site"), isPresented: list.$showGroupByDomainConfirm) {
                    Button("Cancel", role: .cancel) {}
                    Button("OK") {
                        list.perform {
                            let changed = try list.manager.groupByDomain(list.sources)
                            list.notice = Notice(isError: false, text: sourcesText("Sources grouped: \(changed)"))
                        }
                    }
                } message: {
                    Text(sourcesText("Grouping by site replaces the groups you have now."))
                }
                .alert(sourcesText("Rename group"), isPresented: BookSourceListView.shows(list.$groupNaming),
                       presenting: list.groupNaming) { group in
                    TextField(sourcesText("Group name"), text: list.$groupNameText)
                    Button("Cancel", role: .cancel) {}
                    Button("OK") {
                        let name = list.groupNameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty, name != group.storedName else { return }
                        list.perform { try list.manager.replaceGroup(group.storedName, with: name, for: group.sources) }
                    }
                } message: { group in
                    Text(group.name)
                }
                .alert(sourcesText("Delete this group"), isPresented: BookSourceListView.shows(list.$deletingGroup),
                       presenting: list.deletingGroup) { group in
                    Button("Cancel", role: .cancel) {}
                    Button("Delete", role: .destructive) { list.delete(group.sources) }
                } message: { group in
                    Text(sourcesText("The group “\(group.name)” and every source in it will be deleted. Sources: \(group.sources.count)"))
                }
                .alert(sourcesText("Paste sources"), isPresented: BookSourceListView.shows(list.$pastedText),
                       presenting: list.pastedText) { pasted in
                    Button("Cancel", role: .cancel) {}
                    Button(sourcesText("Import")) { list.importSources(pasted.data) }
                } message: { pasted in
                    Text(sourcesText("Sources found: \(pasted.count). A source with the same address is replaced."))
                }
        }
    }
}

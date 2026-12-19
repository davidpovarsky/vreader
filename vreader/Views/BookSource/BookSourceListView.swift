// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Upstream: Modules/Features/BookSource/
// BookSourceListView.swift, BookSourceRowViews.swift and BookSourceAddFlow.swift.
// Use the host's SwiftData identity, Legado importer and existing navigation stack.

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Manages the user's list of book sources with enable/disable toggles.
struct BookSourceListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BookSource.customOrder) private var sources: [BookSource]

    @State private var isShowingEditor = false
    @State private var isShowingSearch = false
    @State private var isShowingLegadoImporter = false
    @State private var isShowingShareSheet = false
    @State private var shareFileURL: URL?
    @State private var legadoImportMessage: String?
    @State private var editingSource: BookSource?

    @State private var searchText = ""
    @State private var selectedIDs = Set<PersistentIdentifier>()
    @State private var showDeleteConfirm = false
    @State private var saveError: String?

    private var visibleSources: [BookSource] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sources }
        return sources.filter {
            $0.sourceName.localizedStandardContains(query)
                || $0.sourceURL.localizedStandardContains(query)
                || $0.sourceGroup?.localizedStandardContains(query) == true
        }
    }

    private var selectedSources: [BookSource] {
        visibleSources.filter { selectedIDs.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if sources.isEmpty {
                emptyView
            } else {
                sourceList
            }
            Divider()
            bottomToolbar
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Book Sources")
        .toolbarTitleDisplayMode(.inline)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search sources"
        )
        .onChange(of: searchText) {
            selectedIDs.removeAll()
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                BookSourceAddToolbarControl(
                    add: { editSource(nil) },
                    importFile: { isShowingLegadoImporter = true }
                )
                Button {
                    isShowingSearch = true
                } label: {
                    Label("Search books", systemImage: "magnifyingglass")
                }
                .accessibilityIdentifier("bookSourceSearch")
                .disabled(!sources.contains(where: \.enabled))
            }
        }
        .navigationDestination(isPresented: $isShowingSearch) {
            if let firstEnabled = sources.first(where: \.enabled) {
                BookSourceSearchView(source: BookSourceSnapshot(from: firstEnabled))
            }
        }
        .navigationDestination(isPresented: $isShowingEditor) {
            BookSourceEditView(
                source: editingSource,
                onSave: saveSource,
                onCancel: { isShowingEditor = false }
            )
        }
        .confirmationDialog("Delete selected sources?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteSources(selectedSources)
            }
        }
        .alert("Save failed", isPresented: .init(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
        .fileImporter(
            isPresented: $isShowingLegadoImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                importLegadoSources(from: url)
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled {
                    legadoImportMessage = error.localizedDescription
                }
            }
        }
        .alert("Import Result", isPresented: .init(
            get: { legadoImportMessage != nil },
            set: { if !$0 { legadoImportMessage = nil } }
        )) {
            Button("OK") { legadoImportMessage = nil }
        } message: {
            Text(legadoImportMessage ?? "")
        }
    }

    private var emptyView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "books.vertical.circle")
                .font(Font.system(size: 64))
                .foregroundStyle(Color.secondary.opacity(0.35))
            Text("No Book Sources")
                .font(Font.title2.weight(.semibold))
                .foregroundStyle(Color.primary)
            Text("Use + to add a source or import a Legado JSON file.")
                .font(Font.subheadline).foregroundColor(Color.secondary)
                .multilineTextAlignment(.center)
            Button {
                isShowingLegadoImporter = true
            } label: {
                Label("Import Legado JSON", systemImage: "square.and.arrow.down")
                    .font(Font.headline).foregroundStyle(Color.white)
                    .padding(.horizontal, 28).padding(.vertical, 13)
                    .background(Color.accentColor).clipShape(Capsule())
            }
            .accessibilityIdentifier("bookSourceLegadoImport")
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("bookSourceEmptyState")
    }

    private var sourceList: some View {
        let visible = visibleSources
        return List {
            ForEach(visible) { source in
                BookSourceRow(
                    source: source,
                    isSelected: selectedIDs.contains(source.id),
                    toggleSelection: { selectedIDs.formSymmetricDifference([source.id]) },
                    toggleEnabled: { setEnabled(!source.enabled, for: [source]) },
                    edit: { editSource(source) },
                    share: { shareSource(source) }
                )
            }
            .onDelete { offsets in deleteSources(offsets.map { visible[$0] }) }
        }
        .overlay {
            if visible.isEmpty {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("bookSourceList")
        .sheet(isPresented: $isShowingShareSheet, onDismiss: {
            if let shareFileURL {
                try? FileManager.default.removeItem(at: shareFileURL)
                self.shareFileURL = nil
            }
        }) {
            if let url = shareFileURL {
                ShareActivityView(activityItems: [url])
                    .ignoresSafeArea()
            }
        }
    }

    private var bottomToolbar: some View {
        let pageIDs = Set(visibleSources.map(\.id))
        let pageSelectedCount = selectedIDs.intersection(pageIDs).count
        let isPageFullySelected = !pageIDs.isEmpty && pageSelectedCount == pageIDs.count
        return HStack(spacing: 0) {
            Button {
                if isPageFullySelected {
                    selectedIDs.subtract(pageIDs)
                } else {
                    selectedIDs.formUnion(pageIDs)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(
                        systemName: isPageFullySelected
                            ? "checkmark.square.fill" : "square"
                    )
                    .font(Font.system(size: 18))
                    .foregroundColor(
                        isPageFullySelected
                            ? Color.accentColor : Color(UIColor.systemGray3))
                    .accessibilityHidden(true)
                    Text("\(pageSelectedCount)/\(pageIDs.count)")
                        .font(Font.system(size: 13))
                        .foregroundColor(Color.primary)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, 16)
            .accessibilityLabel("Select All")
            .accessibilityValue("\(pageSelectedCount)/\(pageIDs.count)")

            Spacer()

            Button {
                selectedIDs.formSymmetricDifference(pageIDs)
            } label: {
                Text("Invert")
                    .font(Font.system(size: 13))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Color(UIColor.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(Color.primary)
            }
            .buttonStyle(.plain)

            Spacer().frame(width: 10)

            Button {
                if pageSelectedCount > 0 {
                    showDeleteConfirm = true
                }
            } label: {
                Text("Delete")
                    .font(Font.system(size: 13))
                    .foregroundColor(pageSelectedCount == 0 ? .secondary : .red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Color(UIColor.systemGray5))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .disabled(pageSelectedCount == 0)

            Spacer().frame(width: 10)

            Menu {
                Button {
                    setEnabled(true, for: selectedSources)
                } label: {
                    Label("Enable Selected", systemImage: "checkmark.circle")
                }
                .disabled(pageSelectedCount == 0)
                Button {
                    setEnabled(false, for: selectedSources)
                } label: {
                    Label("Disable Selected", systemImage: "xmark.circle")
                }
                .disabled(pageSelectedCount == 0)
            } label: {
                Label("More", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.vertical, 6)
        .disabled(sources.isEmpty)
    }

    private func editSource(_ source: BookSource?) {
        editingSource = source
        isShowingEditor = true
    }

    private func saveSource(_ draft: YueduBookSourceDraft) -> String? {
        if sources.contains(where: { $0.sourceURL == draft.trimmedURL && $0.id != editingSource?.id }) {
            return String(localized: "This source URL is already in use.")
        }
        let transaction = ModelContext(modelContext.container)
        let target: BookSource
        if let editingSource {
            guard let stored = transaction.model(for: editingSource.id) as? BookSource else {
                return String(localized: "Could not save changes.")
            }
            target = stored
        } else {
            target = BookSource(sourceURL: draft.trimmedURL, sourceName: draft.sourceName)
            transaction.insert(target)
        }
        draft.apply(to: target)
        do {
            try transaction.save()
            isShowingEditor = false
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func setEnabled(_ enabled: Bool, for entries: [BookSource]) {
        let changed = entries.filter { $0.enabled != enabled }
        for source in changed { source.enabled = enabled }
        do {
            try modelContext.save()
        } catch {
            for source in changed { source.enabled = !enabled }
            saveError = error.localizedDescription
        }
    }

    private func deleteSources(_ entries: [BookSource]) {
        // Keep a failed batch independent of unrelated edits in the host context.
        let transaction = ModelContext(modelContext.container)
        for source in entries {
            if let stored = transaction.model(for: source.id) as? BookSource {
                transaction.delete(stored)
            }
        }
        do {
            try transaction.save()
            selectedIDs.subtract(entries.map(\.id))
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: - Source Sharing (D07b)

    private func shareSource(_ source: BookSource) {
        do {
            let data = try SourceSharingService.exportSource(source)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("json")
            try data.write(to: url, options: .atomic)
            shareFileURL = url
            isShowingShareSheet = true
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: - Legado Import (D05)

    private func importLegadoSources(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }

        guard let data = try? Data(contentsOf: url) else {
            legadoImportMessage = String(localized: "Could not read file.")
            return
        }

        do {
            let imported = try LegadoImporter.importSources(from: data)
            let transaction = ModelContext(modelContext.container)
            for source in imported {
                transaction.insert(source)
            }
            try transaction.save()
            legadoImportMessage = String(localized: "Imported \(imported.count) source(s).")
        } catch {
            legadoImportMessage = String(localized: "Import failed: \(error.localizedDescription)")
        }
    }
}

private struct BookSourceAddToolbarControl: View {
    let add: () -> Void
    let importFile: () -> Void

    var body: some View {
        Menu {
            Button(action: add) {
                Label("Add Source", systemImage: "plus")
            }
            .accessibilityIdentifier("bookSourceCreate")
            Divider()
            Button(action: importFile) {
                Label("Import Legado sources", systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("bookSourceImportMenu")
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Add source")
        .accessibilityIdentifier("bookSourceAdd")
    }
}

private struct BookSourceRow: View {
    let source: BookSource
    let isSelected: Bool
    let toggleSelection: () -> Void
    let toggleEnabled: () -> Void
    let edit: () -> Void
    let share: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                toggleSelection()
            } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(Font.system(size: 20))
                    .foregroundColor(isSelected ? Color.accentColor : Color(UIColor.systemGray3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select \(source.sourceName)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .padding(.trailing, 12)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(source.sourceName)
                        .font(Font.body)
                        .foregroundColor(source.enabled ? .primary : .secondary)
                        .lineLimit(1)

                    if let group = source.sourceGroup, !group.isEmpty {
                        Text(group)
                            .font(Font.system(size: 13))
                            .foregroundColor(Color.secondary)
                            .lineLimit(1)
                    }
                }

                if !source.sourceURL.isEmpty {
                    Text(source.sourceURL)
                        .font(Font.system(size: 11))
                        .foregroundColor(Color.secondary.opacity(0.6))
                        .lineLimit(1)
                }
                sourceTypeBadge(source.sourceType)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: edit)
            .accessibilityAction(named: Text("Edit Source")) { edit() }

            Toggle(
                "",
                isOn: Binding(
                    get: { source.enabled },
                    set: { _ in toggleEnabled() }
                )
            )
            .labelsHidden()
            .accessibilityLabel("Enable \(source.sourceName)")
            .padding(.trailing, 4)

            Button {
                edit()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(Font.body)
                    .foregroundColor(Color.secondary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .accessibilityLabel("Edit Source")

            Menu {
                Button(action: share) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } label: {
                Label("More", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .padding(.trailing, 12)
        }
        .padding(.vertical, 14)
        .opacity(source.enabled ? 1 : 0.6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bookSource_\(source.sourceURL)")
    }

    private func sourceTypeBadge(_ type: Int) -> some View {
        let (label, color): (LocalizedStringKey, Color) = switch type {
        case 1: ("Audio", .purple)
        case 2: ("Image", .orange)
        case 3: ("File", .gray)
        default: ("Text", .blue)
        }

        return Text(label)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

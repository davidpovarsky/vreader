// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Upstream: Modules/Features/BookSource/
// BookSourceEditView.swift (61de5034) and RuleEditorSheet.swift (0e9445e2).
// A sheet with its own navigation stack, as upstream. The host persists a subset of Legado rule fields.

import Combine
import SwiftUI
import UIKit

struct BookSourceEditView: View {
    private let existing: BookSource?
    private let original: YueduBookSourceDraft
    private let onSave: (YueduBookSourceDraft) -> String?
    private let onCancel: () -> Void
    @State private var source: YueduBookSourceDraft
    @State private var selectedTab: EditTab = .base
    @State private var editingField: BookSourceFieldSpec?
    @State private var showDiscardConfirm = false
    @State private var saveError: String?

    enum EditTab: String, CaseIterable, Identifiable {
        case base = "Basic"
        case search = "Search"
        case info = "Details"
        case toc = "TOC"
        case content = "Content"
        var id: String { rawValue }
    }

    init(source: BookSource?, onSave: @escaping (YueduBookSourceDraft) -> String?, onCancel: @escaping () -> Void) {
        let draft = YueduBookSourceDraft(source)
        existing = source
        original = draft
        _source = State(initialValue: draft)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Edit Source", selection: $selectedTab) {
                    ForEach(EditTab.allCases) { tab in
                        Text(LocalizedStringKey(tab.rawValue)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(.systemGray6))

                tabContent
            }
            .navigationTitle(existing == nil ? Text("New Source") : Text("Edit Source"))
            .toolbarTitleDisplayMode(.inline)
            .sourcesPageSurface()
            .interactiveDismissDisabled(source != original)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if source != original {
                            showDiscardConfirm = true
                        } else {
                            onCancel()
                        }
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        saveError = onSave(source)
                    } label: {
                        Label("Save", systemImage: "checkmark")
                    }
                    .disabled(!source.canSave)
                    .accessibilityIdentifier("bookSourceSaveButton")
                }
            }
            .sheet(item: $editingField) { spec in
                RuleEditorSheet(
                    spec: spec,
                    initialValue: source[keyPath: spec.keyPath]
                ) { newValue in
                    source[keyPath: spec.keyPath] = newValue
                }
            }
            .alert("Discard changes?", isPresented: $showDiscardConfirm) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard", role: .destructive, action: onCancel)
            }
            .alert("Save failed", isPresented: .init(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK") { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .base:    baseTab
        case .search:  ruleTab(specs: FieldCatalog.search)
        case .info:    ruleTab(specs: FieldCatalog.info)
        case .toc:     ruleTab(specs: FieldCatalog.toc)
        case .content: ruleTab(specs: FieldCatalog.content)
        }
    }

    // MARK: 基本

    private var baseTab: some View {
        Form {
            Section {
                Picker("Type", selection: $source.sourceType) {
                    Text("Text").tag(0)
                    Text("Audio").tag(1)
                    Text("Image").tag(2)
                    Text("File").tag(3)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("bookSourceTypePicker")
                Toggle("Enabled", isOn: $source.enabled)
            }
            .sourcesSectionSurface()

            Section {
                TextField("Source URL", text: $source.sourceURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("bookSourceURLField")
                TextField("Source Name", text: $source.sourceName)
                    .accessibilityIdentifier("bookSourceNameField")
                TextField("Group (optional)", text: $source.sourceGroup)
                TextField("Search URL (use {{key}})", text: $source.searchURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Custom Headers (JSON)", text: $source.header)
                    .font(.system(.body, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .sourcesSectionSurface()
        }
        .listStyle(.insetGrouped)
    }

    private func ruleTab(specs: [BookSourceFieldSpec]) -> some View {
        Form {
            Section {
                ForEach(specs) { spec in
                    fieldRow(spec)
                }
            }
            .sourcesSectionSurface()
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Field Row

    @ViewBuilder
    private func fieldRow(_ spec: BookSourceFieldSpec) -> some View {
        Button {
            editingField = spec
        } label: {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(spec.label)
                        .font(Font.caption)
                        .foregroundColor(Color.secondary)
                    Text(displayValue(for: spec))
                        .font(Font.system(size: 13, design: .monospaced))
                        .foregroundColor(displayValueIsEmpty(spec) ? Color.secondary.opacity(0.6) : Color.primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(Font.caption2)
                    .foregroundColor(Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spec.label)
        .accessibilityValue(displayValue(for: spec))
        .accessibilityHint("Edit rule")
    }

    private func displayValue(for spec: BookSourceFieldSpec) -> String {
        let value = source[keyPath: spec.keyPath]
        return value.isEmpty ? "—" : value
    }

    private func displayValueIsEmpty(_ spec: BookSourceFieldSpec) -> Bool {
        source[keyPath: spec.keyPath].isEmpty
    }

}

private struct BookSourceFieldSpec: Identifiable {
    let label: LocalizedStringKey
    let keyPath: WritableKeyPath<YueduBookSourceDraft, String>
    var id: WritableKeyPath<YueduBookSourceDraft, String> { keyPath }
}

@MainActor
private enum FieldCatalog {
    static let search: [BookSourceFieldSpec] = [
        .init(label: "Book List", keyPath: \.searchBookList),
        .init(label: "Name", keyPath: \.searchName),
        .init(label: "Author", keyPath: \.searchAuthor),
        .init(label: "Book URL", keyPath: \.searchBookUrl),
        .init(label: "Cover URL", keyPath: \.searchCoverUrl),
    ]
    static let info: [BookSourceFieldSpec] = [
        .init(label: "Name", keyPath: \.infoName),
        .init(label: "Author", keyPath: \.infoAuthor),
        .init(label: "Introduction", keyPath: \.infoIntro),
        .init(label: "Cover URL", keyPath: \.infoCoverUrl),
        .init(label: "TOC URL", keyPath: \.infoTocUrl),
    ]
    static let toc: [BookSourceFieldSpec] = [
        .init(label: "Chapter List", keyPath: \.tocChapterList),
        .init(label: "Chapter Name", keyPath: \.tocChapterName),
        .init(label: "Chapter URL", keyPath: \.tocChapterUrl),
        .init(label: "Next TOC URL", keyPath: \.tocNextTocUrl),
    ]
    static let content: [BookSourceFieldSpec] = [
        .init(label: "Content", keyPath: \.contentRule),
        .init(label: "Next Content URL", keyPath: \.contentNextUrl),
        .init(label: "Replace Regex", keyPath: \.contentReplaceRegex),
    ]
}

struct YueduBookSourceDraft: Equatable {
    var enabled = true
    var sourceURL = ""
    var sourceName = ""
    var sourceGroup = ""
    var sourceType = 0
    var searchURL = ""
    var header = ""

    // Search rule fields
    var searchBookList = ""
    var searchName = ""
    var searchAuthor = ""
    var searchBookUrl = ""
    var searchCoverUrl = ""

    // Book info rule fields
    var infoName = ""
    var infoAuthor = ""
    var infoIntro = ""
    var infoCoverUrl = ""
    var infoTocUrl = ""

    // TOC rule fields
    var tocChapterList = ""
    var tocChapterName = ""
    var tocChapterUrl = ""
    var tocNextTocUrl = ""

    // Content rule fields
    var contentRule = ""
    var contentNextUrl = ""
    var contentReplaceRegex = ""

    var canSave: Bool {
        BookSource.validateSourceURL(sourceURL)
            && !sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(_ source: BookSource?) {
        guard let source else { return }

        enabled = source.enabled
        sourceURL = source.sourceURL
        sourceName = source.sourceName
        sourceGroup = source.sourceGroup ?? ""
        sourceType = source.sourceType
        searchURL = source.searchURL ?? ""
        header = source.header ?? ""

        if let search = source.ruleSearch {
            searchBookList = search.bookList ?? ""
            searchName = search.name ?? ""
            searchAuthor = search.author ?? ""
            searchBookUrl = search.bookUrl ?? ""
            searchCoverUrl = search.coverUrl ?? ""
        }

        if let info = source.ruleBookInfo {
            infoName = info.name ?? ""
            infoAuthor = info.author ?? ""
            infoIntro = info.intro ?? ""
            infoCoverUrl = info.coverUrl ?? ""
            infoTocUrl = info.tocUrl ?? ""
        }

        if let toc = source.ruleToc {
            tocChapterList = toc.chapterList ?? ""
            tocChapterName = toc.chapterName ?? ""
            tocChapterUrl = toc.chapterUrl ?? ""
            tocNextTocUrl = toc.nextTocUrl ?? ""
        }

        if let content = source.ruleContent {
            contentRule = content.content ?? ""
            contentNextUrl = content.nextContentUrl ?? ""
            contentReplaceRegex = content.replaceRegex ?? ""
        }
    }

    var trimmedURL: String {
        sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func apply(to target: BookSource) {
        target.enabled = enabled
        target.sourceURL = trimmedURL
        target.sourceName = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        target.sourceGroup = sourceGroup.isEmpty ? nil : sourceGroup
        target.sourceType = sourceType
        target.searchURL = searchURL.isEmpty ? nil : searchURL
        target.header = header.isEmpty ? nil : header
        target.lastUpdateTime = Date()

        // Preserve untouched raw rule payloads if a newer source added fields.
        let previous = YueduBookSourceDraft(target)
        if buildSearchRule() != previous.buildSearchRule() {
            target.updateSearchRule(buildSearchRule())
        }
        if buildBookInfoRule() != previous.buildBookInfoRule() {
            target.updateBookInfoRule(buildBookInfoRule())
        }
        if buildTocRule() != previous.buildTocRule() {
            target.updateTocRule(buildTocRule())
        }
        if buildContentRule() != previous.buildContentRule() {
            target.updateContentRule(buildContentRule())
        }

    }

    // MARK: - Rule Builders

    private func buildSearchRule() -> BSSearchRule? {
        let rule = BSSearchRule(
            bookList: searchBookList.nilIfEmpty,
            name: searchName.nilIfEmpty,
            author: searchAuthor.nilIfEmpty,
            bookUrl: searchBookUrl.nilIfEmpty,
            coverUrl: searchCoverUrl.nilIfEmpty
        )
        return rule.hasAnyField ? rule : nil
    }

    private func buildBookInfoRule() -> BSBookInfoRule? {
        let rule = BSBookInfoRule(
            name: infoName.nilIfEmpty,
            author: infoAuthor.nilIfEmpty,
            intro: infoIntro.nilIfEmpty,
            coverUrl: infoCoverUrl.nilIfEmpty,
            tocUrl: infoTocUrl.nilIfEmpty
        )
        return rule.hasAnyField ? rule : nil
    }

    private func buildTocRule() -> BSTocRule? {
        let rule = BSTocRule(
            chapterList: tocChapterList.nilIfEmpty,
            chapterName: tocChapterName.nilIfEmpty,
            chapterUrl: tocChapterUrl.nilIfEmpty,
            nextTocUrl: tocNextTocUrl.nilIfEmpty
        )
        return rule.hasAnyField ? rule : nil
    }

    private func buildContentRule() -> BSContentRule? {
        let rule = BSContentRule(
            content: contentRule.nilIfEmpty,
            nextContentUrl: contentNextUrl.nilIfEmpty,
            replaceRegex: contentReplaceRegex.nilIfEmpty
        )
        return rule.hasAnyField ? rule : nil
    }
}

// MARK: - String Extension

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// hasAnyField extensions live in BookSourceRules.swift

// MARK: - Rule Editor Bottom Sheet

/// Bottom-sheet rule editor (MD3's `SourceEditFieldSheet` equivalent) with an
/// insert-chips row above the keyboard — the iOS stand-in for Legado/Sigma's
/// `KeyboardToolPop` toolbar. Tapping a chip inserts its text at the cursor.
private struct RuleEditorSheet: View {
    let spec: BookSourceFieldSpec
    let initialValue: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @StateObject private var bridge = RuleTextViewBridge()

    /// The insert chips, mirroring Legado's default `keyboardAssists.json` set
    /// (`@css:`, `<js></js>`, `{{}}`, `##`, `&&`, `%%`, `||`, `$.`, `@text`,
    /// `textNodes`, `ownText`, `all`, `,{"webView": true}` …).
    private static let insertChips: [String] = [
        "@css:", "@js:", "@XPath:", "@webjs:", "@Json:", "<js></js>",
        "{{}}", "##", "&&", "%%", "||", "//", "$.",
        "@text", "@href", "@src", "@alt", "@html",
        "textNodes", "ownText", "all", #",{"webView": true}"#
    ]

    init(spec: BookSourceFieldSpec, initialValue: String, onSave: @escaping (String) -> Void) {
        self.spec = spec
        self.initialValue = initialValue
        self.onSave = onSave
        _text = State(initialValue: initialValue)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                chipBar
                Divider()
                RuleTextView(text: $text, font: UIFont.monospacedSystemFont(ofSize: 14, weight: .regular), bridge: bridge)
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                Spacer(minLength: 0)
            }
            .navigationTitle(spec.label)
            .toolbarTitleDisplayMode(.inline)
            .sourcesPageSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onSave(text)
                        dismiss()
                    } label: {
                        Text("Done")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        text = ""
                    } label: {
                        Label("Clear", systemImage: "trash")
                    }
                }
            }
            .onAppear {
                bridge.textView?.becomeFirstResponder()
            }
        }
    }

    /// One horizontally scrollable row of insert chips above the editor.
    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Self.insertChips, id: \.self) { chip in
                    Button {
                        insert(chip)
                    } label: {
                        Text(chip)
                            .font(Font.system(size: 12, design: .monospaced))
                            .foregroundColor(Color.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(chip)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(.systemGray6))
        .accessibilityLabel("Insert rule")
    }

    private func insert(_ chip: String) {
        if let textView = bridge.textView {
            textView.insertText(chip)
        } else {
            text += chip
        }
    }
}

// MARK: - UITextView Bridge

/// Shared reference to the underlying `UITextView` so chips can insert at the
/// live cursor position (SwiftUI `TextEditor` exposes no selection API).
/// MainActor-isolated because it hands out a `UITextView`. `ObservableObject`
/// predates concurrency and declares `objectWillChange` non-isolated, so the
/// conformance is `@preconcurrency`: SwiftUI only touches the publisher from the
/// main actor anyway, and the alternative (a `nonisolated` stored publisher)
/// isn't expressible — `ObservableObjectPublisher` is not `Sendable`.
@MainActor
private final class RuleTextViewBridge: @preconcurrency ObservableObject {
    /// No `@Published` properties, so the default publisher is not synthesized —
    /// provide it explicitly.
    let objectWillChange = ObservableObjectPublisher()
    weak var textView: UITextView?
}
/// Monospaced `UITextView` that syncs `text` both ways and exposes the view to
/// `RuleTextViewBridge` for cursor-position inserts.
private struct RuleTextView: UIViewRepresentable {
    @Binding var text: String
    let font: UIFont
    let bridge: RuleTextViewBridge

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.font = font
        textView.backgroundColor = .clear
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.text = text
        textView.delegate = context.coordinator
        bridge.textView = textView
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        bridge.textView = uiView
        // Only rewrite when the value changed outside the text view (e.g. 清空) —
        // replacing text on every keystroke would reset the cursor.
        if uiView.text != text {
            uiView.text = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RuleTextView

        init(_ parent: RuleTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
        }
    }
}

// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookDetail/
// BookDetailComponents.swift (BookDetailSectionHeader, BookDetailSectionRule,
// BookDetailInfoSection, BookDetailIntroSection, BookDetailChapterRow, BookDetailChapterSection)
// and Modules/Features/Bookshelf/RemoteLibraryBookDetailView.swift (the action's status).
// A description is always plain text here: a source's HTML, Markdown and web formats are not
// rendered. Video, genre and paid-chapter parts are left out.

import SwiftUI

/// A section title in Apple's store style. One that leads to the rest of what it shows is a
/// button, its chevron after its name; `trailing` is a quiet count at the far end.
struct BookDetailSectionHeader: View {
    let title: String
    /// What the title does, as VoiceOver's hint and a Voice Control name.
    var actionTitle: String?
    var action: (() -> Void)?
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let action {
                Button(action: action) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                        titleText
                        Image(systemName: "chevron.forward")
                            .font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: DSLayout.minimumTapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityHint(actionTitle ?? "")
                .accessibilityInputLabels([title] + [actionTitle].compactMap { $0 })
                .accessibilityAddTraits(.isHeader)
            } else {
                titleText
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: DSSpacing.sm)
            if let trailing {
                Text(trailing)
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .monospacedDigit()
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(DSFont.title3.weight(.bold))
            .foregroundStyle(DSColor.textPrimary)
    }
}

/// The hairline that ends a section, under the section's own content, so a section with nothing
/// to show leaves no line.
struct BookDetailSectionRule: View {
    var body: some View {
        Divider()
            .padding(.top, DSSpacing.md)
    }
}

/// How the running action stands, under the hero: its progress and cancellation, or its outcome.
struct BookDetailActionStatus: View {
    @ObservedObject var actions: CatalogActionModel

    var body: some View {
        if actions.action != nil || actions.message != nil {
            VStack(spacing: DSSpacing.sm) {
                if let action = actions.action {
                    ProgressView(action.progressTitle)
                    Button(sourcesText("Cancel"), role: .cancel) { actions.cancel() }
                        .frame(minHeight: DSLayout.minimumTapTarget)
                }
                if let message = actions.message {
                    Text(message)
                        .font(DSFont.subheadline)
                        .foregroundStyle(actions.failed ? DSColor.destructive : DSColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("detail.message")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DSSpacing.lg)
        }
    }
}

// MARK: - Information

/// One fact of the copy, or a choice made in place from the fact's own menu.
struct BookDetailInfoItem: Identifiable {
    let id: String
    let label: String
    let value: String
    var choice: BookDetailInfoChoice?
}

/// The options an information item picks among, shown as a native menu of one `Picker`.
struct BookDetailInfoChoice {
    struct Option: Identifiable {
        let id: String
        let title: String
    }

    let options: [Option]
    let selection: Binding<String>
}

/// The copy's facts as Apple Books' store lists a book's: a titled section at the foot of the
/// page, each fact its label in bold over its value in grey, no hairline between them.
struct BookDetailInfoSection: View {
    let items: [BookDetailInfoItem]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                BookDetailSectionHeader(title: sourcesText("Information"))
                VStack(spacing: 0) {
                    ForEach(items) { cell($0) }
                }
            }
            .padding(.horizontal, DSSpacing.lg)
        }
    }

    @ViewBuilder
    private func cell(_ item: BookDetailInfoItem) -> some View {
        if let choice = item.choice {
            Menu {
                Picker(item.label, selection: choice.selection) {
                    ForEach(choice.options) { Text($0.title).tag($0.id) }
                }
            } label: {
                row(item)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.label)
            .accessibilityValue(item.value)
            .accessibilityIdentifier("detail.info.\(item.id)")
        } else {
            row(item)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.label)
                .accessibilityValue(item.value)
                .accessibilityIdentifier("detail.info.\(item.id)")
        }
    }

    private func row(_ item: BookDetailInfoItem) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(item.label)
                .fontWeight(.semibold)
                .foregroundStyle(DSColor.textPrimary)
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                Text(item.value)
                    .foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                if item.choice != nil {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(DSFont.caption2.weight(.semibold))
                        .foregroundStyle(DSColor.textSecondary)
                        .accessibilityHidden(true)
                }
            }
        }
        .font(DSFont.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, DSSpacing.sm)
        .frame(minHeight: item.choice == nil ? nil : DSLayout.minimumTapTarget)
    }
}

// MARK: - Description

/// The description, clamped to four lines with "More" under it, which opens the whole of it on
/// a page of its own. Whether the text overflows is estimated from its length and line breaks
/// rather than measured: the text comes from a source and can be any length.
struct BookDetailIntroSection: View {
    let text: String
    @State private var isExpanded = false

    private static let collapsedLineLimit = 4
    /// Roughly that many lines of alphabetic text at the default text size across a phone.
    /// Upstream's estimate, 80, is for Chinese characters, twice as wide.
    private static let collapsedCharacterEstimate = 160

    private var mayOverflow: Bool {
        text.count > Self.collapsedCharacterEstimate
            || text.reduce(0) { $1.isNewline ? $0 + 1 : $0 } >= Self.collapsedLineLimit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            BookDetailSectionHeader(title: sourcesText("Description"))
            Text(text)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(Self.collapsedLineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
            if mayOverflow {
                Button { isExpanded = true } label: {
                    Text(sourcesText("More"))
                        .font(DSFont.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(minHeight: DSLayout.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            BookDetailSectionRule()
        }
        .padding(.horizontal, DSSpacing.lg)
        .sheet(isPresented: $isExpanded) { whole }
    }

    private var whole: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(DSFont.body)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DSSpacing.lg)
            }
            .background(DSColor.groupedBackground.ignoresSafeArea())
            .navigationTitle(sourcesText("Description"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { isExpanded = false } label: {
                        Label(sourcesText("Close"), systemImage: "xmark").labelStyle(.iconOnly)
                    }
                    .accessibilityIdentifier("detail.intro.close")
                }
            }
        }
    }
}

// MARK: - Chapters

/// One of the few chapter rows on a detail page: quiet, grey, with no chevron and no hairline.
struct BookDetailChapterRow: View {
    let title: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: DSLayout.minimumTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// The chapter section: its title, which opens the whole list, with the count at the far end,
/// and under it the newest chapter, then the one last read here or the first, with loading,
/// error and empty states in place of the rows.
struct BookDetailChapterSection: View {
    let titles: [String]
    let isLoading: Bool
    let errorMessage: String?
    /// The chapter last opened from this page.
    let resumeIndex: Int?
    let canOpen: Bool
    let onRetry: () -> Void
    let onShowAll: () -> Void
    let onOpen: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            BookDetailSectionHeader(
                title: sourcesText("Contents"),
                actionTitle: titles.isEmpty ? nil : sourcesText("See all"),
                action: titles.isEmpty ? nil : onShowAll,
                trailing: titles.isEmpty ? nil : sourcesText("\(titles.count) chapters")
            )
            content
            BookDetailSectionRule()
        }
        .padding(.horizontal, DSSpacing.lg)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && titles.isEmpty {
            ProgressView(sourcesText("Loading the contents…"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSSpacing.lg)
        } else if let errorMessage, titles.isEmpty {
            VStack(spacing: DSSpacing.sm) {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Retry", action: onRetry)
                    .buttonStyle(.bordered)
                    .tint(DSColor.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSSpacing.lg)
        } else if titles.isEmpty {
            Text(sourcesText("No chapters"))
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DSSpacing.lg)
        } else {
            let last = titles.count - 1
            // One column of labels as wide as the widest, so the titles line up in every language.
            Grid(alignment: .leading, horizontalSpacing: DSSpacing.md, verticalSpacing: 0) {
                labelled(sourcesText("Latest"), index: last)
                if last > 0 {
                    let resume = resumeIndex.flatMap { (0..<last).contains($0) ? $0 : nil }
                    labelled(resume == nil ? sourcesText("Beginning") : sourcesText("Last read"), index: resume ?? 0)
                }
            }
        }
    }

    private func labelled(_ label: String, index: Int) -> some View {
        GridRow(alignment: .center) {
            Text(label)
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
                .lineLimit(1)
                .fixedSize()
            BookDetailChapterRow(title: titles[index], isEnabled: canOpen) { onOpen(index) }
        }
    }
}

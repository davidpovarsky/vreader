// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookSource/
// BookSourceRowViews.swift (BookSourceRow, BookSourceGroupHeaderRow) and
// SourceValidationListHeader.swift (the stats card and the grouping switch).
// Left out, as the host has no engine for them: validation and its pages, login, variables and
// pinning. Moving to the top or bottom changes the source's place instead. Host: a tap on the
// row's text opens the editor and the type badge stays; the row is not merged into one
// accessibility element, so its switch and buttons keep their own names.

import SwiftUI

// MARK: - Header

/// Stats card and layout switch at the top of the book source list.
struct BookSourceListHeader: View {
    let enabled: Int
    let searchable: Int
    let total: Int
    /// Grouped ⇄ flat layout switch.
    @Binding var grouped: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            statsCard
            HStack {
                Text(sourcesText("All \(total)"))
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
                    .monospacedDigit()
                Spacer()
                groupingToggle
            }
        }
        .padding(.vertical, DSSpacing.sm)
    }

    private var statsCard: some View {
        VStack(spacing: 0) {
            statRow(icon: "checkmark.circle.fill", title: sourcesText("Enabled"), value: "\(enabled) / \(total)")
            Divider()
            statRow(icon: "magnifyingglass.circle.fill", title: sourcesText("Can be searched"), value: "\(searchable)")
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.xs)
        .interfaceCardSurface(in: RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
    }

    private func statRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: icon)
                .foregroundStyle(DSColor.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textPrimary)
            Spacer()
            Text(value)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .monospacedDigit()
        }
        .padding(.vertical, DSSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    private var groupingToggle: some View {
        Button { grouped.toggle() } label: {
            Image(systemName: grouped ? "list.bullet.indent" : "list.bullet")
                .font(DSFont.subheadline)
                .foregroundStyle(grouped ? DSColor.accent : DSColor.textSecondary)
                .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sourcesText("List layout"))
        .accessibilityValue(grouped ? sourcesText("Grouped") : sourcesText("Not grouped"))
        .accessibilityIdentifier("bookSourceGrouping")
    }
}

// MARK: - Source row

/// Everything a source row's controls and menu can do.
struct BookSourceRowActions {
    var toggleSelection: (BookSource) -> Void
    var toggleEnabled: (BookSource) -> Void
    var showInfo: (BookSource) -> Void
    var search: (BookSource) -> Void
    var edit: (BookSource) -> Void
    var copyJSON: (BookSource) -> Void
    var export: (BookSource) -> Void
    var pickGroup: (BookSource, BookSourceRowGroupScope) -> Void
    var moveToTop: (BookSource) -> Void
    var moveToBottom: (BookSource) -> Void
    var delete: (BookSource) -> Void
}

struct BookSourceRow: View {
    let source: BookSource
    let isSelected: Bool
    /// The group this row's "Move to group" acts on: the one it is listed under.
    let groupScope: BookSourceRowGroupScope
    let actions: BookSourceRowActions

    private var name: String {
        source.sourceName.isEmpty ? sourcesText("Unnamed source") : source.sourceName
    }

    var body: some View {
        HStack(spacing: 0) {
            Button { actions.toggleSelection(source) } label: {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(DSFont.fixed(size: 20))
                    .foregroundStyle(isSelected ? DSColor.accent : Color(uiColor: .systemGray3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select \(source.sourceName)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .padding(.leading, DSSpacing.lg + DSSpacing.xs)
            .padding(.trailing, 12)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(DSFont.toolbarIcon)
                        .foregroundStyle(source.enabled ? DSColor.textPrimary : DSColor.textSecondary)
                        .lineLimit(1)
                    if let group = source.sourceGroup, !group.isEmpty {
                        Text(verbatim: "(\(group))")
                            .font(DSFont.fixed(size: 13))
                            .foregroundStyle(DSColor.textSecondary)
                            .lineLimit(1)
                            .accessibilityLabel(group)
                    }
                }
                if !source.sourceURL.isEmpty {
                    Text(source.sourceURL)
                        .font(DSFont.fixed(size: 11))
                        .foregroundStyle(DSColor.textSecondary.opacity(0.6))
                        .lineLimit(1)
                }
                BookSourceTypeBadge(type: source.sourceType)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { actions.edit(source) }
            .accessibilityAction(named: Text("Edit Source")) { actions.edit(source) }

            Toggle("", isOn: Binding(get: { source.enabled }, set: { _ in actions.toggleEnabled(source) }))
                .labelsHidden()
                .scaleEffect(0.85)
                .accessibilityLabel("Enable \(source.sourceName)")
                .padding(.trailing, 4)

            Button { actions.edit(source) } label: {
                Image(systemName: "square.and.pencil")
                    .font(DSFont.toolbarIcon)
                    .foregroundStyle(DSColor.textSecondary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .accessibilityLabel("Edit Source")

            menu
                .padding(.trailing, 12)
        }
        .padding(.vertical, 14)
        .opacity(source.enabled ? 1 : 0.6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bookSource_\(source.sourceURL)")
    }

    private var menu: some View {
        Menu {
            Button { actions.showInfo(source) } label: {
                Label(sourcesText("Details"), systemImage: "info.circle")
            }
            if source.canBeSearched {
                Button { actions.search(source) } label: { Label("Search", systemImage: "magnifyingglass") }
            }
            Button { actions.edit(source) } label: { Label("Edit", systemImage: "pencil") }
            Button { actions.toggleSelection(source) } label: {
                Label(isSelected ? sourcesText("Deselect") : sourcesText("Select this source"),
                      systemImage: isSelected ? "checkmark.circle.fill" : "checkmark.circle")
            }
            Divider()
            Button { actions.toggleEnabled(source) } label: {
                Label(source.enabled ? sourcesText("Disable") : sourcesText("Enable"),
                      systemImage: source.enabled ? "pause.circle" : "play.circle")
            }
            Button { actions.pickGroup(source, groupScope) } label: {
                Label(sourcesText("Move to group"), systemImage: "folder")
            }
            Divider()
            Button { actions.export(source) } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Button { actions.copyJSON(source) } label: {
                Label(sourcesText("Copy JSON"), systemImage: "doc.on.doc")
            }
            Divider()
            Button { actions.moveToTop(source) } label: {
                Label(sourcesText("Move to top"), systemImage: "arrow.up.to.line")
            }
            Button { actions.moveToBottom(source) } label: {
                Label(sourcesText("Move to bottom"), systemImage: "arrow.down.to.line")
            }
            Divider()
            Button(role: .destructive) { actions.delete(source) } label: {
                Label("Delete", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(DSFont.toolbarIcon)
                .foregroundStyle(DSColor.textSecondary)
                .rotationEffect(.degrees(90))
                .frame(minWidth: 24, minHeight: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("More")
    }
}

/// What a source gives. A host mark: upstream's row has the source's last validation here.
private struct BookSourceTypeBadge: View {
    let type: Int

    var body: some View {
        let (label, color): (LocalizedStringKey, Color) = switch type {
        case 1: ("Audio", .purple)
        case 2: ("Image", .orange)
        case 3: ("File", .gray)
        default: ("Text", .blue)
        }
        Text(label)
            .font(DSFont.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14))
            .foregroundStyle(color)
            .clipShape(Capsule())
            .padding(.top, 2)
    }
}

extension BookSource {
    /// Whether the search page can ask it: it is on and says where and how to search.
    var canBeSearched: Bool {
        enabled && searchURL?.contains(where: { !$0.isWhitespace }) == true && ruleSearch != nil
    }
}

// MARK: - Group header row

struct BookSourceGroupActions {
    var toggleExpansion: (BookSourceRowGroup) -> Void
    var rename: (BookSourceRowGroup) -> Void
    var pickMergeTarget: (BookSourceRowGroup) -> Void
    var setEnabled: (BookSourceRowGroup, Bool) -> Void
    var select: (BookSourceRowGroup) -> Void
    var copyToPasteboard: (BookSourceRowGroup) -> Void
    var export: (BookSourceRowGroup) -> Void
    var delete: (BookSourceRowGroup) -> Void
}

/// The chevron leads the title and the whole title area toggles the group; the trailing menu
/// holds the group-level operations.
struct BookSourceGroupHeaderRow: View {
    let group: BookSourceRowGroup
    let expanded: Bool
    let actions: BookSourceGroupActions

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            Button { actions.toggleExpansion(group) } label: {
                HStack(spacing: DSSpacing.sm) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                        .font(DSFont.caption.weight(.semibold))
                        .foregroundStyle(DSColor.textSecondary)
                        .frame(width: DSSpacing.md)
                        .accessibilityHidden(true)
                    Text(group.name)
                        .font(DSFont.toolbarIcon)
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                    Text(group.sources.count.formatted())
                        .font(DSFont.fixed(size: 12))
                        .foregroundStyle(DSColor.textSecondary)
                        .monospacedDigit()
                    Spacer(minLength: 0)
                }
                .frame(minHeight: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(group.name + ", " + group.sources.count.formatted())
            .accessibilityValue(expanded ? sourcesText("Expanded") : sourcesText("Collapsed"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("bookSourceGroup_\(group.name)")

            menu
        }
        .padding(.horizontal, DSSpacing.md)
    }

    private var menu: some View {
        Menu {
            Button { actions.rename(group) } label: {
                Label(sourcesText("Rename group"), systemImage: "pencil")
            }
            Button { actions.pickMergeTarget(group) } label: {
                Label(sourcesText("Merge into another group"), systemImage: "arrow.triangle.merge")
            }
            Divider()
            Button { actions.setEnabled(group, true) } label: {
                Label(sourcesText("Enable all"), systemImage: "play.circle")
            }
            Button { actions.setEnabled(group, false) } label: {
                Label(sourcesText("Disable all"), systemImage: "pause.circle")
            }
            Divider()
            Button { actions.select(group) } label: {
                Label(sourcesText("Select this group"), systemImage: "checkmark.circle")
            }
            Button { actions.export(group) } label: {
                Label(sourcesText("Export this group"), systemImage: "square.and.arrow.up")
            }
            Button { actions.copyToPasteboard(group) } label: {
                Label(sourcesText("Copy this group"), systemImage: "doc.on.doc")
            }
            Divider()
            Button(role: .destructive) { actions.delete(group) } label: {
                Label(sourcesText("Delete this group"), systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(DSFont.toolbarIcon)
                .foregroundStyle(DSColor.textSecondary)
                .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(sourcesText("Group actions"))
    }
}

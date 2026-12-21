// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookSource/
// BookSourceGroupPickerSheet.swift.

import SwiftUI

/// Moving one source, or merging a whole group: one searchable list of groups.
struct BookSourceGroupPickerSheet: View {
    let title: String
    /// What the pick applies to: the source's name, or the group's.
    let subtitle: String
    let candidates: [BookSourceGroups.Count]
    /// The groups the pick came from; offering to create one again would do nothing.
    let excluded: Set<String>
    /// The row that leaves the group and joins none; absent when there is no one group to leave.
    let defaultGroupTitle: String?
    /// Whether the search text can become a new group.
    let allowsNewGroup: Bool
    /// One row each, for a source listed under none of its several groups.
    var leavableGroups: [String] = []
    let onLeave: (String) -> Void
    /// Empty leaves the group and joins none.
    let onSelect: (String) -> Void

    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func matches(_ name: String) -> Bool {
        trimmedQuery.isEmpty || name.localizedStandardContains(trimmedQuery)
    }

    private var newGroupName: String? {
        // A comma separates groups in the stored field, so it cannot be part of a name.
        guard allowsNewGroup, BookSourceGroups.names(in: trimmedQuery) == [trimmedQuery],
              !excluded.contains(trimmedQuery), !candidates.contains(where: { $0.name == trimmedQuery }) else { return nil }
        return trimmedQuery
    }

    var body: some View {
        let shown = candidates.filter { matches($0.name) }
        let leavable = leavableGroups.filter(matches)
        let leavesDefault = defaultGroupTitle.map(matches) ?? false
        NavigationStack {
            List {
                Section {
                    Text(subtitle)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                }
                .listRowBackground(Color.clear)

                if leavesDefault, let defaultGroupTitle {
                    Section {
                        Button { select("") } label: {
                            Label(defaultGroupTitle, systemImage: "folder.badge.minus")
                                .foregroundStyle(DSColor.textPrimary)
                        }
                    }
                    .sourcesSectionSurface()
                }

                if !leavable.isEmpty {
                    Section {
                        ForEach(leavable, id: \.self) { group in
                            Button {
                                onLeave(group)
                                dismiss()
                            } label: {
                                Label(sourcesText("Remove from “\(group)”"), systemImage: "folder.badge.minus")
                                    .foregroundStyle(DSColor.textPrimary)
                            }
                        }
                    }
                    .sourcesSectionSurface()
                }

                if !shown.isEmpty {
                    Section {
                        ForEach(shown) { candidate in
                            Button { select(candidate.name) } label: {
                                HStack(spacing: DSSpacing.sm) {
                                    Text(candidate.name)
                                        .foregroundStyle(DSColor.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: DSSpacing.sm)
                                    Text(candidate.count.formatted())
                                        .font(DSFont.subheadline)
                                        .foregroundStyle(DSColor.textSecondary)
                                        .monospacedDigit()
                                }
                            }
                            .accessibilityLabel(candidate.name)
                            .accessibilityValue(candidate.count.formatted())
                        }
                    }
                    .sourcesSectionSurface()
                }

                if let newGroupName {
                    Section {
                        Button { select(newGroupName) } label: {
                            Label(sourcesText("New group “\(newGroupName)”"), systemImage: "folder.badge.plus")
                                .foregroundStyle(DSColor.accent)
                        }
                    }
                    .sourcesSectionSurface()
                }

                if shown.isEmpty && leavable.isEmpty && !leavesDefault && newGroupName == nil {
                    Section {
                        Text(allowsNewGroup && trimmedQuery.isEmpty
                             ? sourcesText("Type a name to make a group") : sourcesText("No matching group"))
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: allowsNewGroup ? sourcesText("Search or name a new group") : sourcesText("Search groups"))
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .sourcesPageSurface()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func select(_ name: String) {
        onSelect(name)
        dismiss()
    }
}

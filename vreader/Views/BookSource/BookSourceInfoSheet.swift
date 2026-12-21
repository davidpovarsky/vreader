// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/BookSource/
// BookSourceInfoSheet.swift. It shows what the host stores; validation, discovery, login and
// comments are left out. Compatibility is the host's own verdict from the import.

import SwiftUI

/// Read-only summary of one book source. Everything shown is stored, so it works offline.
struct BookSourceInfoSheet: View {
    let source: BookSource
    @Environment(\.dismiss) private var dismiss

    private var typeText: String {
        switch source.sourceType {
        case 1: String(localized: "Audio")
        case 2: String(localized: "Image")
        case 3: String(localized: "File")
        default: String(localized: "Text")
        }
    }

    private var compatibilityText: String? {
        switch source.compatibilityLevel {
        case "Full": sourcesText("Fully supported")
        case "Limited": sourcesText("Partly supported")
        case "Unsupported": sourcesText("Not supported")
        default: nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    infoRow(sourcesText("Name"), value: source.sourceName.isEmpty ? sourcesText("Unnamed source") : source.sourceName)
                    infoRow(sourcesText("Group"), value: source.sourceGroup.flatMap { $0.isEmpty ? nil : $0 }
                        ?? BookSourceGroups.defaultName)
                    infoRow(sourcesText("Address"), value: source.sourceURL, monospaced: true)
                    infoRow(sourcesText("Type"), value: typeText)
                }
                .sourcesSectionSurface()

                Section {
                    infoRow(sourcesText("Status"), value: source.enabled ? sourcesText("On") : sourcesText("Off"))
                    if let compatibilityText { infoRow(sourcesText("Compatibility"), value: compatibilityText) }
                    if let updated = source.lastUpdateTime {
                        infoRow(sourcesText("Last updated"), value: updated.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                .sourcesSectionSurface()

                Section {
                    ruleRow(sourcesText("Search rules"), present: source.searchURL?.isEmpty == false && source.ruleSearch != nil)
                    ruleRow(sourcesText("Book details rules"), present: source.ruleBookInfo != nil)
                    ruleRow(sourcesText("Contents rules"), present: source.ruleToc?.chapterList?.isEmpty == false)
                    ruleRow(sourcesText("Chapter text rules"), present: source.ruleContent?.content?.isEmpty == false)
                } header: {
                    Text(sourcesText("Rules")).foregroundStyle(DSColor.textSecondary)
                }
                .sourcesSectionSurface()
            }
            .sourcesPageSurface()
            .navigationTitle(sourcesText("Details"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Label(sourcesText("Close"), systemImage: "xmark").labelStyle(.iconOnly)
                    }
                }
            }
        }
    }

    private func infoRow(_ label: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(label)
                .font(DSFont.caption)
                .foregroundStyle(DSColor.textSecondary)
            Text(value)
                .font(monospaced ? DSFont.fixed(size: 13, design: .monospaced) : DSFont.subheadline)
                .foregroundStyle(DSColor.textPrimary)
                .textSelection(.enabled)
        }
        .padding(.vertical, DSSpacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func ruleRow(_ label: String, present: Bool) -> some View {
        HStack {
            Text(label)
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textPrimary)
            Spacer()
            Image(systemName: present ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(present ? Color.green : DSColor.textSecondary.opacity(0.5))
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(present ? sourcesText("Set") : sourcesText("Not set"))
    }
}

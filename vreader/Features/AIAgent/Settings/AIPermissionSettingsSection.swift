// Purpose: Settings sections for AI permissions, spoiler boundaries, and capability toggles.

#if canImport(UIKit)
import SwiftUI

struct AIPermissionSettingsSection: View {
    @Bindable var viewModel: AIAgentSettingsViewModel
    let theme: ReaderThemeV2

    var body: some View {
        Section {
            Picker("Read Ahead & Spoilers", selection: Binding(
                get: { viewModel.preferences.readAheadMode },
                set: { newMode in viewModel.setReadAheadMode(newMode) }
            )) {
                Text("Never read ahead").tag(AIReadAheadMode.neverReadAhead)
                Text("Ask before reading ahead").tag(AIReadAheadMode.askBeforeReadingAhead)
                Text("Whole book allowed").tag(AIReadAheadMode.wholeBookAllowed)
            }
            .accessibilityIdentifier("readAheadPicker")

            permissionRow(title: String(localized: "Read current book"), category: .readCurrentBook)
            permissionRow(title: String(localized: "Read other books"), category: .readOtherBooks)
            permissionRow(title: String(localized: "Navigate reader"), category: .navigateReader)
            permissionRow(title: String(localized: "Write annotations"), category: .writeAnnotations)
            permissionRow(title: String(localized: "Modify annotations"), category: .modifyAnnotations)
            permissionRow(title: String(localized: "External network (MCP)"), category: .externalNetwork)

            // Deletion/removal: Strictly always ask
            HStack {
                Text("Delete notes & bookmarks")
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                Spacer()
                Text("Always ask")
                    .font(.subheadline)
                    .foregroundStyle(ReadrDesign.muted)
            }
            .accessibilityIdentifier("deletePermissionRow")
        } header: {
            SettingsSectionHeader(theme: theme, title: String(localized: "Permissions & Spoilers"))
        }
        .listRowBackground(ReadrPalette(theme: theme).elevated)
    }

    private func permissionRow(title: String, category: AIToolPermissionCategory) -> some View {
        Picker(title, selection: Binding(
            get: { viewModel.permission(for: category) },
            set: { newDecision in viewModel.setPermission(category, policy: newDecision) }
        )) {
            Text("Allow").tag(AIToolPermissionDecision.allow)
            Text("Ask").tag(AIToolPermissionDecision.ask)
            Text("Deny").tag(AIToolPermissionDecision.deny)
        }
    }
}
#endif

// Readr's restrained library chrome, retaining every VReader toolbar action.
import SwiftUI

struct LibraryNavBar: View {
    let viewMode: LibraryViewMode
    let isAIChatAvailable: Bool
    let isSearchEnabled: Bool
    let syncMonitor: SyncStatusMonitor?
    let onSettings: () -> Void
    let onSearchToggle: () -> Void
    let onViewModeToggle: () -> Void
    let onCollections: () -> Void
    let onOPDSCatalogs: () -> Void
    let onAIChat: () -> Void
    let onImport: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                settingsButton
                if let syncMonitor { SyncStatusView(monitor: syncMonitor) }
                Spacer(minLength: 12)
                secondaryActions
                aiButton
                importButton
            }
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    settingsButton
                    if let syncMonitor { SyncStatusView(monitor: syncMonitor) }
                    Spacer(minLength: 8)
                    aiButton
                    importButton
                }
                HStack(spacing: 4) {
                    secondaryActions
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, LibraryCardTokens.shellEdgePadding)
        .padding(.vertical, 4)
        .background(ReadrDesign.canvas)
    }

    private var settingsButton: some View {
        LibraryPillButton(systemImage: "gearshape", accessibilityLabel: "Settings",
                          accessibilityIdentifier: "settingsToolbarButton", action: onSettings)
    }

    @ViewBuilder private var secondaryActions: some View {
        if isSearchEnabled {
            LibraryPillButton(systemImage: "magnifyingglass", accessibilityLabel: "Search",
                             accessibilityIdentifier: "librarySearchToggleButton", action: onSearchToggle)
        }
        LibraryPillButton(systemImage: viewMode == .grid ? "list.bullet" : "square.grid.2x2",
                         accessibilityLabel: viewMode == .grid ? "Switch to list view" : "Switch to grid view",
                         accessibilityIdentifier: "viewModeToggle", action: onViewModeToggle)
        LibraryPillButton(systemImage: "folder", accessibilityLabel: "Collections",
                         accessibilityIdentifier: "collectionsToolbarButton", action: onCollections)
        LibraryPillButton(systemImage: "globe", accessibilityLabel: "OPDS Catalogs",
                         accessibilityIdentifier: "opdsCatalogsToolbarButton", action: onOPDSCatalogs)
    }

    @ViewBuilder private var aiButton: some View {
        if isAIChatAvailable {
            Button(action: onAIChat) {
                Text(ReadrDesign.aiGlyph)
                    .font(ReadrDesign.serif(21))
                    .foregroundStyle(ReadrDesign.iris)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("AI Chat")
            .accessibilityIdentifier("aiChatToolbarButton")
        }
    }

    private var importButton: some View {
        Button(action: onImport) {
            Label("Import", systemImage: "plus")
                .font(ReadrDesign.sans(12, weight: .semibold, relativeTo: .callout))
                .fixedSize()
                .padding(.horizontal, 13)
                .frame(minHeight: 44)
                .foregroundStyle(ReadrDesign.ink)
                .background(ReadrDesign.paper, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(ReadrDesign.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Import books")
        .accessibilityIdentifier("importBooksToolbarButton")
    }
}

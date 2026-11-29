// Readr's restrained library chrome, retaining every VReader toolbar action.
import SwiftUI

struct LibraryNavBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var windowBarInsets = ReadrWindowBarInsets.zero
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
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityLayout
            } else {
                standardLayout
            }
        }
        .padding(windowBarInsets.horizontalPadding(
            minimum: LibraryCardTokens.shellEdgePadding, layoutDirection: layoutDirection
        ))
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(ReadrDesign.canvas)
        .background {
            ReadrWindowBarProbe { windowBarInsets = $0 }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // Keep every action visible when text grows beyond the compact toolbar.
    private var accessibilityLayout: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                settingsButton
                Spacer(minLength: 8)
                aiButton
            }
            HStack(spacing: 4) {
                secondaryActions
                Spacer(minLength: 0)
            }
            importButton
            if let syncMonitor { SyncStatusView(monitor: syncMonitor) }
        }
    }

    private var standardLayout: some View {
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
                    // This is an icon with an accessible label, not body text.
                    .font(.system(size: 21, design: .serif))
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
                .readrSans(12, weight: .semibold, relativeTo: .callout)
                .fixedSize(horizontal: false, vertical: true)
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
